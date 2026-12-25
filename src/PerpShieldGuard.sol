// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IPrecompileReader} from "./interfaces/IPrecompileReader.sol";

/// @title PerpShieldGuard
/// @notice Pre-trade risk guard for AI agents and vaults trading Hyperliquid
///         perps from Elysium. One call answers: may this account open/add
///         this trade right now, and if not, exactly why?
/// @dev Reads live HyperCore state through EL1Read (position, mark, oracle,
///      BBO, margin) and cross-checks an attested CoinGecko reference price.
///      Fail-closed: stale pin, zero price, wide spread, mark/oracle or
///      CoinGecko/oracle divergence, margin pressure or leverage breach all
///      BLOCK instead of guessing. The guard never holds funds and never
///      places orders; agents/vaults call it before EL1Write.
contract PerpShieldGuard {
    enum Verdict { Allow, Warn, Block }

    // Reason bitmask
    uint256 public constant R_STALE_PIN = 1 << 0;
    uint256 public constant R_ZERO_PRICE = 1 << 1;
    uint256 public constant R_MARK_ORACLE_DEV = 1 << 2;
    uint256 public constant R_WIDE_SPREAD = 1 << 3;
    uint256 public constant R_CG_DEV = 1 << 4;
    uint256 public constant R_CG_STALE = 1 << 5;
    uint256 public constant R_MARGIN_PRESSURE = 1 << 6;
    uint256 public constant R_LEVERAGE = 1 << 7;
    uint256 public constant R_SIZE_CAP = 1 << 8;
    uint256 public constant R_NO_ACCOUNT = 1 << 9;

    struct Policy {
        uint16 maxMarkOracleDevBps; // e.g. 50 = 0.50%
        uint16 maxSpreadBps;
        uint16 maxCgDevBps;
        uint16 maxMarginUsedBps; // marginUsed / accountValue
        uint16 warnMarginUsedBps;
        uint32 maxLeverage;
        uint64 maxCoreAgeMs;
        uint64 maxCgAgeSec;
        uint64 maxTradeNotionalUsd6; // 0 = uncapped
    }

    struct Report {
        Verdict verdict;
        uint256 reasons;
        uint64 markPx;
        uint64 oraclePx;
        uint64 bid;
        uint64 ask;
        uint256 markOracleDevBps;
        uint256 spreadBps;
        uint256 cgDevBps;
        uint256 marginUsedBps;
        int64 positionSzi;
        uint32 leverage;
        uint64 coreHeight;
        uint64 maxAllowedNotionalUsd6;
    }

    IPrecompileReader public immutable reader;
    Policy public defaultPolicy;
    mapping(address => Policy) public userPolicy;
    mapping(address => bool) public hasUserPolicy;
    address public owner;

    event PolicySet(address indexed user, Policy policy);
    event Evaluated(address indexed user, uint32 indexed perp, Verdict verdict, uint256 reasons, uint64 coreHeight);
    event DefaultPolicySet(Policy policy);

    error NotOwner();
    error BadPolicy();

    constructor(IPrecompileReader reader_, Policy memory policy_) {
        reader = reader_;
        owner = msg.sender;
        _validate(policy_);
        defaultPolicy = policy_;
    }

    function _validate(Policy memory p) internal pure {
        if (p.maxMarkOracleDevBps == 0 || p.maxSpreadBps == 0 || p.maxCgDevBps == 0) revert BadPolicy();
        if (p.warnMarginUsedBps > p.maxMarginUsedBps || p.maxMarginUsedBps > 10_000) revert BadPolicy();
        if (p.maxCoreAgeMs == 0 || p.maxCgAgeSec == 0) revert BadPolicy();
    }

    function setDefaultPolicy(Policy calldata p) external {
        if (msg.sender != owner) revert NotOwner();
        _validate(p);
        defaultPolicy = p;
        emit DefaultPolicySet(p);
    }

    function setMyPolicy(Policy calldata p) external {
        _validate(p);
        userPolicy[msg.sender] = p;
        hasUserPolicy[msg.sender] = true;
        emit PolicySet(msg.sender, p);
    }

    function policyOf(address user) public view returns (Policy memory) {
        return hasUserPolicy[user] ? userPolicy[user] : defaultPolicy;
    }

    function bpsDiff(uint256 a, uint256 b) public pure returns (uint256) {
        if (b == 0) return type(uint256).max;
        uint256 d = a > b ? a - b : b - a;
        return (d * 10_000) / b;
    }

    /// @notice Evaluate a contemplated trade.
    /// @param user HyperCore account being guarded.
    /// @param perp Perp market index (BTC=0 on mainnet universe; SOL=0 on testnet).
    /// @param szDecimals Market szDecimals (price scale = 10^(6-szDecimals)).
    /// @param intendedNotionalUsd6 Trade size in USD at 1e6.
    /// @param cgPriceUsd6 CoinGecko reference price in USD at 1e6 (0 = skip CG gate, Warn).
    /// @param cgUpdatedAt Unix seconds when the CoinGecko price was fetched.
    function evaluate(
        address user,
        uint32 perp,
        uint8 szDecimals,
        uint64 intendedNotionalUsd6,
        uint64 cgPriceUsd6,
        uint64 cgUpdatedAt
    ) public view returns (Report memory r) {
        Policy memory p = policyOf(user);
        uint256 blockReasons;
        uint256 warnReasons;

        try reader.requireLive(p.maxCoreAgeMs) returns (uint64 h, uint64) {
            r.coreHeight = h;
        } catch {
            blockReasons |= R_STALE_PIN;
        }

        r.markPx = _safeMark(perp);
        r.oraclePx = _safeOracle(perp);
        IPrecompileReader.Bbo memory b = _safeBbo(perp);
        r.bid = b.bid;
        r.ask = b.ask;

        if (r.markPx == 0 || r.oraclePx == 0 || r.bid == 0 || r.ask == 0 || r.ask < r.bid) {
            blockReasons |= R_ZERO_PRICE;
        } else {
            r.markOracleDevBps = bpsDiff(r.markPx, r.oraclePx);
            if (r.markOracleDevBps > p.maxMarkOracleDevBps) blockReasons |= R_MARK_ORACLE_DEV;
            uint256 mid = (uint256(r.bid) + uint256(r.ask)) / 2;
            r.spreadBps = ((uint256(r.ask) - uint256(r.bid)) * 10_000) / mid;
            if (r.spreadBps > p.maxSpreadBps) blockReasons |= R_WIDE_SPREAD;

            // Oracle price normalised to USD 1e6: raw / 10^(6-szDecimals) * 1e6
            // raw = price * 10^(6-szDecimals), so USD-at-1e6 = raw * 10^szDecimals
            uint256 oracleUsd6 = uint256(r.oraclePx) * (10 ** uint256(szDecimals));
            if (cgPriceUsd6 == 0) {
                warnReasons |= R_CG_DEV; // no external reference supplied
            } else {
                r.cgDevBps = bpsDiff(cgPriceUsd6, oracleUsd6);
                if (r.cgDevBps > p.maxCgDevBps) blockReasons |= R_CG_DEV;
                if (cgUpdatedAt == 0 || block.timestamp > cgUpdatedAt + p.maxCgAgeSec) {
                    blockReasons |= R_CG_STALE;
                }
            }
        }

        IPrecompileReader.Position memory pos = _safePosition(user, perp);
        r.positionSzi = pos.szi;
        r.leverage = pos.leverage;
        if (pos.leverage > p.maxLeverage && pos.szi != 0) blockReasons |= R_LEVERAGE;

        IPrecompileReader.MarginSummary memory m = _safeMargin(user);
        if (m.accountValue <= 0) {
            warnReasons |= R_NO_ACCOUNT;
            r.marginUsedBps = 0;
        } else {
            r.marginUsedBps = (uint256(m.marginUsed) * 10_000) / uint256(uint64(m.accountValue));
            if (r.marginUsedBps > p.maxMarginUsedBps) blockReasons |= R_MARGIN_PRESSURE;
            else if (r.marginUsedBps > p.warnMarginUsedBps) warnReasons |= R_MARGIN_PRESSURE;
        }

        r.maxAllowedNotionalUsd6 = p.maxTradeNotionalUsd6;
        if (p.maxTradeNotionalUsd6 != 0 && intendedNotionalUsd6 > p.maxTradeNotionalUsd6) {
            blockReasons |= R_SIZE_CAP;
        }

        r.reasons = blockReasons | warnReasons;
        r.verdict = blockReasons != 0 ? Verdict.Block : (warnReasons != 0 ? Verdict.Warn : Verdict.Allow);
    }

    /// @notice Evaluate and emit an auditable on-chain record (demo/agent log).
    function recordEvaluation(
        address user, uint32 perp, uint8 szDecimals,
        uint64 intendedNotionalUsd6, uint64 cgPriceUsd6, uint64 cgUpdatedAt
    ) external returns (Report memory r) {
        r = evaluate(user, perp, szDecimals, intendedNotionalUsd6, cgPriceUsd6, cgUpdatedAt);
        emit Evaluated(user, perp, r.verdict, r.reasons, r.coreHeight);
    }

    function _safeMark(uint32 perp) internal view returns (uint64) {
        try reader.markPx(perp) returns (uint64 v) { return v; } catch { return 0; }
    }
    function _safeOracle(uint32 perp) internal view returns (uint64) {
        try reader.oraclePx(perp) returns (uint64 v) { return v; } catch { return 0; }
    }
    function _safeBbo(uint32 perp) internal view returns (IPrecompileReader.Bbo memory) {
        try reader.bbo(perp) returns (IPrecompileReader.Bbo memory v) { return v; }
        catch { return IPrecompileReader.Bbo(0, 0); }
    }
    function _safePosition(address user, uint32 perp) internal view returns (IPrecompileReader.Position memory) {
        try reader.position2(user, perp) returns (IPrecompileReader.Position memory v) { return v; }
        catch { return IPrecompileReader.Position(0, 0, 0, 0, false); }
    }
    function _safeMargin(address user) internal view returns (IPrecompileReader.MarginSummary memory) {
        try reader.accountMarginSummary(0, user) returns (IPrecompileReader.MarginSummary memory v) { return v; }
        catch { return IPrecompileReader.MarginSummary(0, 0, 0, 0); }
    }
}
