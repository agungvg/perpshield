// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IPrecompileReader} from "./interfaces/IPrecompileReader.sol";

/// @title EL1ReadAdapter
/// @notice Selectorless staticcalls to Elysium EL1Read precompiles.
/// @dev Addresses verified against elysium.kinetiq.xyz/docs/el1read-available-data
///      (updated 24 Dec 2026). Live on Elysium testnet (99801) in alpha;
///      mainnet (99901) returned empty 0x for the same reads on 25 Dec 2026,
///      so every read here fails closed on empty/short returndata.
contract EL1ReadAdapter is IPrecompileReader {
    address internal constant POSITION2 = address(0x813);
    address internal constant MARK_PX = address(0x806);
    address internal constant ORACLE_PX = address(0x807);
    address internal constant L1_BLOCK = address(0x809);
    address internal constant BBO = address(0x80E);
    address internal constant MARGIN = address(0x80F);
    address internal constant STATUS = address(0xE15);

    error PrecompileUnavailable(address target);
    error BadReturnLength(address target, uint256 length);

    function _read(address target, bytes memory input, uint256 minLen) internal view returns (bytes memory out) {
        bool ok;
        (ok, out) = target.staticcall(input);
        if (!ok) revert PrecompileUnavailable(target);
        if (out.length < minLen) revert BadReturnLength(target, out.length);
    }

    function markPx(uint32 perp) external view returns (uint64) {
        return abi.decode(_read(MARK_PX, abi.encode(perp), 32), (uint64));
    }
    function oraclePx(uint32 perp) external view returns (uint64) {
        return abi.decode(_read(ORACLE_PX, abi.encode(perp), 32), (uint64));
    }
    function bbo(uint32 asset) external view returns (Bbo memory) {
        return abi.decode(_read(BBO, abi.encode(asset), 64), (Bbo));
    }
    function position2(address user, uint32 perp) external view returns (Position memory) {
        return abi.decode(_read(POSITION2, abi.encode(user, perp), 160), (Position));
    }
    function accountMarginSummary(uint32 perpDex, address user) external view returns (MarginSummary memory) {
        return abi.decode(_read(MARGIN, abi.encode(perpDex, user), 128), (MarginSummary));
    }
    function l1BlockNumber() external view returns (uint64) {
        return abi.decode(_read(L1_BLOCK, bytes(""), 32), (uint64));
    }
    function requireLive(uint64 maxCoreAgeMs) external view returns (uint64 coreHeight, uint64 coreTimeMs) {
        // 0xE15 is the exception: it uses ordinary Solidity selectors.
        (bool ok, bytes memory out) =
            STATUS.staticcall(abi.encodeWithSignature("requireLive(uint64)", maxCoreAgeMs));
        if (!ok || out.length < 64) revert PrecompileUnavailable(STATUS);
        return abi.decode(out, (uint64, uint64));
    }
}
