// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/InvoicePay.sol";

/// @notice Deploy InvoicePay to QDay Aevum Testnet (chain 44005).
/// @dev Usage:
///   forge script script/Deploy.s.sol:Deploy \
///     --rpc-url https://rpc-test.qday.info --broadcast \
///     --private-key $(cat deployer.key)
///   tUSD8 on Aevum Testnet: 0x456569838f1d43009A91ebA4263147Afd7233483
contract Deploy is Script {
    address public constant TUSD8 = 0x456569838f1d43009A91ebA4263147Afd7233483;

    function run() external returns (InvoicePay deployed) {
        vm.startBroadcast();
        deployed = new InvoicePay(TUSD8);
        vm.stopBroadcast();
        console.log("InvoicePay deployed at:", address(deployed));
        console.log("Token (tUSD8):", TUSD8);
    }
}
