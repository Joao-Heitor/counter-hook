// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.26;

import {console} from "forge-std/console.sol";
import {Script} from "forge-std/Script.sol";
import {CounterHook} from "../src/CounterHook.sol";

import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";
import {HookMiner} from "v4-periphery/src/utils/HookMiner.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";

contract CounterScript is Script {
    // https://getfoundry.sh/guides/deterministic-deployments-using-create2/#getting-started
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    // https://docs.uniswap.org/contracts/v4/deployments#base-sepolia-84532
    address internal constant POOL_MANAGER = 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408;

    function run() public {
        // uint256 privateKey = vm.envUint("PRIVATE_KEY");

        // Hook contracts must have specific flags encoded in the address
        uint160 flags = uint160(Hooks.AFTER_SWAP_FLAG);

        // Mine a salt that will produce a hook address with the correct flags
        bytes memory constructorArgs = abi.encode(POOL_MANAGER);
        (address hookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, flags, type(CounterHook).creationCode, constructorArgs);

        console.log("Hook Address: %s", hookAddress);
        console.logBytes32(salt);

        vm.startBroadcast();

        // Deploy the hook using CREATE2
        new CounterHook{salt: salt}(IPoolManager(POOL_MANAGER));

        vm.stopBroadcast();
    }
}
