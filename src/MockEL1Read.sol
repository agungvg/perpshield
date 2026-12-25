// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;
import {IPrecompileReader} from "./interfaces/IPrecompileReader.sol";
/// @notice Test/demo double for EL1Read. NOT a precompile; labelled mock.
contract MockEL1Read is IPrecompileReader {
    uint64 public mark; uint64 public oracle; uint64 public bid; uint64 public ask;
    Position public pos; MarginSummary public margin; uint64 public height = 123456;
    bool public live = true;
    function setPrices(uint64 m, uint64 o, uint64 b, uint64 a) external { mark=m; oracle=o; bid=b; ask=a; }
    function setPosition(int64 szi, uint32 lev) external { pos = Position(szi, 0, 0, lev, false); }
    function setMargin(int64 av, uint64 used) external { margin = MarginSummary(av, used, 0, av); }
    function setLive(bool v) external { live = v; }
    function markPx(uint32) external view returns (uint64) { return mark; }
    function oraclePx(uint32) external view returns (uint64) { return oracle; }
    function bbo(uint32) external view returns (Bbo memory) { return Bbo(bid, ask); }
    function position2(address, uint32) external view returns (Position memory) { return pos; }
    function accountMarginSummary(uint32, address) external view returns (MarginSummary memory) { return margin; }
    function l1BlockNumber() external view returns (uint64) { return height; }
    function requireLive(uint64) external view returns (uint64, uint64) {
        require(live, "stale");
        return (height, uint64(block.timestamp * 1000));
    }
}
