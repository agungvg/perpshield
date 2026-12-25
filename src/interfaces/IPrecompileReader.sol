// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @notice HyperCore state as served by Elysium EL1Read precompiles.
/// @dev Field layouts follow Hyperliquid L1Read / Elysium EL1Read docs:
///      prices at 10^(6-szDecimals), sizes at 10^szDecimals, USD at 10^6.
interface IPrecompileReader {
    struct Position {
        int64 szi;
        uint64 entryNtl;
        int64 isolatedRawUsd;
        uint32 leverage;
        bool isIsolated;
    }
    struct Bbo {
        uint64 bid;
        uint64 ask;
    }
    struct MarginSummary {
        int64 accountValue;
        uint64 marginUsed;
        uint64 ntlPos;
        int64 rawUsd;
    }
    function markPx(uint32 perp) external view returns (uint64);
    function oraclePx(uint32 perp) external view returns (uint64);
    function bbo(uint32 asset) external view returns (Bbo memory);
    function position2(address user, uint32 perp) external view returns (Position memory);
    function accountMarginSummary(uint32 perpDex, address user) external view returns (MarginSummary memory);
    function l1BlockNumber() external view returns (uint64);
    /// @notice Reverts if the pinned HyperCore snapshot is stale/unavailable.
    function requireLive(uint64 maxCoreAgeMs) external view returns (uint64 coreHeight, uint64 coreTimeMs);
}
