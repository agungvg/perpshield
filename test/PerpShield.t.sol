// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;
import {PerpShieldGuard} from "../src/PerpShieldGuard.sol";
import {MockEL1Read} from "../src/MockEL1Read.sol";
import {EL1ReadAdapter} from "../src/EL1ReadAdapter.sol";

interface Vm { function warp(uint256) external; }
contract PerpShieldTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    MockEL1Read mock;
    PerpShieldGuard guard;
    address user = address(0xBEEF);

    function policy() internal pure returns (PerpShieldGuard.Policy memory) {
        return PerpShieldGuard.Policy(50, 30, 100, 8000, 6000, 10, 2000, 300, 50_000_000000);
    }
    function setUp() public {
        mock = new MockEL1Read();
        // SOL-like: szDecimals=2, price $62.01 -> raw 620100, tight book
        mock.setPrices(620100, 620106, 619900, 620300);
        mock.setPosition(100, 5);
        mock.setMargin(10_000_000000, 2_000_000000); // $10k acct, 20% used
        guard = new PerpShieldGuard(mock, policy());
    }
    function _eval(uint64 cg, uint64 cgAt, uint64 notional) internal view returns (PerpShieldGuard.Report memory) {
        return guard.evaluate(user, 0, 2, notional, cg, cgAt);
    }
    function testAllowHealthy() public view {
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 10_000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Allow, "allow");
        require(r.reasons == 0, "no reasons");
        require(r.coreHeight == 123456, "height");
    }
    function testBlockMarkOracleDeviation() public {
        mock.setPrices(650000, 620106, 649800, 650200);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block dev");
        require(r.reasons & guard.R_MARK_ORACLE_DEV() != 0, "reason dev");
    }
    function testBlockWideSpread() public {
        mock.setPrices(620100, 620106, 600000, 640000);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block spread");
        require(r.reasons & guard.R_WIDE_SPREAD() != 0, "reason spread");
    }
    function testBlockCoinGeckoDivergence() public view {
        // CoinGecko says $70 while HyperCore oracle says $62.01 -> >1% gate
        PerpShieldGuard.Report memory r = _eval(70_000000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block cg");
        require(r.reasons & guard.R_CG_DEV() != 0, "reason cg");
        require(r.cgDevBps > 1000, "cg bps");
    }
    function testBlockStaleCoinGecko() public {
        vm.warp(1_800_000_000);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp) - 10_000, 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block cg stale");
        require(r.reasons & guard.R_CG_STALE() != 0, "reason cg stale");
    }
    function testWarnNoCoinGecko() public view {
        PerpShieldGuard.Report memory r = _eval(0, 0, 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Warn, "warn no cg");
    }
    function testBlockMarginPressure() public {
        mock.setMargin(10_000_000000, 9_000_000000); // 90% used
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block margin");
        require(r.marginUsedBps == 9000, "margin bps");
    }
    function testWarnMargin() public {
        mock.setMargin(10_000_000000, 7_000_000000);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Warn, "warn margin");
    }
    function testBlockLeverageAndSizeCap() public {
        mock.setPosition(100, 25);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 60_000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block lev/size");
        require(r.reasons & guard.R_LEVERAGE() != 0, "lev reason");
        require(r.reasons & guard.R_SIZE_CAP() != 0, "size reason");
    }
    function testBlockStalePinFailClosed() public {
        mock.setLive(false);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block stale pin");
        require(r.reasons & guard.R_STALE_PIN() != 0, "stale reason");
    }
    function testBlockZeroPriceFailClosed() public {
        mock.setPrices(0, 0, 0, 0);
        PerpShieldGuard.Report memory r = _eval(62_040000, uint64(block.timestamp), 1000_000000);
        require(r.verdict == PerpShieldGuard.Verdict.Block, "block zero");
    }
    function testAdapterFailsClosedWithoutPrecompile() public {
        EL1ReadAdapter a = new EL1ReadAdapter();
        // Local EVM: 0x806 has no code -> empty return -> must revert, not return 0 silently via adapter
        try a.markPx(0) returns (uint64) { revert("should revert"); } catch {}
    }
    function testBpsDiff() public view {
        require(guard.bpsDiff(101, 100) == 100, "bps");
        require(guard.bpsDiff(100, 100) == 0, "bps0");
    }
}
