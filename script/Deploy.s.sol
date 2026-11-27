// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BagiDuit} from "../src/BagiDuit.sol";

/// @dev Minimal script cheatcodes, declared locally so this script needs no
///      external library. `forge script` drives any contract exposing run().
interface ScriptCheatCodes {
    function envUint(string calldata name) external returns (uint256);
    function envAddress(string calldata name) external returns (address);
    function startBroadcast(uint256 privateKey) external;
    function stopBroadcast() external;
}

/// @notice Deploys BagiDuit against the official tUSD8 token.
/// @dev Usage (the key is read from the local keyfile by the shell — it is
///      never typed on the command line and never printed):
///        DEPLOYER_PRIVATE_KEY=$(cat .deployer-key) \
///        TUSD8_ADDRESS=0x456569838f1d43009A91ebA4263147Afd7233483 \
///        forge script script/Deploy.s.sol:DeployBagiDuit \
///          --rpc-url https://rpc-test.qday.info --broadcast
contract DeployBagiDuit {
    ScriptCheatCodes internal constant VM = ScriptCheatCodes(0x7109709ECfa91a80626fF3989D68f67F5b1DD12D);

    function run() public returns (BagiDuit deployed) {
        uint256 deployerKey = VM.envUint("DEPLOYER_PRIVATE_KEY");
        address tusd8 = VM.envAddress("TUSD8_ADDRESS");
        VM.startBroadcast(deployerKey);
        deployed = new BagiDuit(tusd8);
        VM.stopBroadcast();
    }
}
