// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;
import {EL1ReadAdapter} from "../src/EL1ReadAdapter.sol";
import {PerpShieldGuard} from "../src/PerpShieldGuard.sol";
interface Vm { function startBroadcast() external; function stopBroadcast() external; }
/// @notice Deploy adapter + guard. Testnet first:
/// forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.elysium.kinetiq.xyz --broadcast --private-key $DEPLOYER_KEY
/// Guard: refuse mainnet unless EL1Read is live there (empty reads fail closed anyway).
contract Deploy {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    function run() external returns (EL1ReadAdapter adapter, PerpShieldGuard guard) {
        require(block.chainid == 99801 || block.chainid == 99901, "not Elysium");
        vm.startBroadcast();
        adapter = new EL1ReadAdapter();
        PerpShieldGuard.Policy memory p = PerpShieldGuard.Policy(50, 30, 100, 8000, 6000, 10, 2000, 300, 50_000_000000);
        guard = new PerpShieldGuard(adapter, p);
        vm.stopBroadcast();
    }
}
