// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Script, console2} from "forge-std/Script.sol";
import {RemaptoResolver} from "../src/RemaptoResolver.sol";
import {NameCoder} from "ens-contracts/utils/NameCoder.sol";

/// @notice Deploy a RemaptoResolver for either .wei or .gwei.
///         Use DeployWei or DeployGwei contracts below.
contract Deploy is Script {
    /// @notice Compute namehash of a single-label TLD: keccak256(bytes32(0) . keccak256(label))
    function _tldNode(string memory label) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(bytes32(0), keccak256(bytes(label))));
    }

    /// @notice Compute namehash of "label.remapto.eth"
    function _parentSuffixNode(string memory label) internal pure returns (bytes32) {
        bytes32 ethNode = NameCoder.ETH_NODE; // namehash("eth")
        bytes32 remaptoNode = NameCoder.namehash(ethNode, keccak256("remapto"));
        bytes32 labelNode = NameCoder.namehash(remaptoNode, keccak256(bytes(label)));
        return labelNode;
    }

    function deploy(string memory tld) public returns (RemaptoResolver resolver) {
        address upstream;
        if (keccak256(bytes(tld)) == keccak256("wei")) {
            upstream = 0x0000000000696760E15f265e828DB644A0c242EB;
        } else if (keccak256(bytes(tld)) == keccak256("gwei")) {
            upstream = 0x9D51D507BC7264d4fE8Ad1cf7Fe191933A0a81d6;
        } else {
            revert("unknown TLD");
        }

        bytes32 tldNode = _tldNode(tld);
        bytes32 parentSuffixNode = _parentSuffixNode(tld);

        vm.broadcast();
        resolver = new RemaptoResolver(tldNode, parentSuffixNode, upstream);
        console2.log("Deployed RemaptoResolver for .%s.remapto.eth at:", tld);
        console2.logAddress(address(resolver));
    }
}

contract DeployWei is Deploy {
    function run() public {
        deploy("wei");
    }
}

contract DeployGwei is Deploy {
    function run() public {
        deploy("gwei");
    }
}