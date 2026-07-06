// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Test, console2} from "forge-std/Test.sol";
import {RemaptoResolver} from "../src/RemaptoResolver.sol";
import {NameCoder} from "ens-contracts/utils/NameCoder.sol";

/// @notice Fork test against live WNS and GNS mainnet contracts.
/// @dev    Run with: forge test --fork-url https://erpc.geep-quillback.ts.net/main/evm/1/ -vv
///         Without --fork-url these tests auto-skip.
contract ForkTest is Test {
    address constant WNS = 0x0000000000696760E15f265e828DB644A0c242EB;
    address constant GNS = 0x9D51D507BC7264d4fE8Ad1cf7Fe191933A0a81d6;

    RemaptoResolver weiResolver;
    RemaptoResolver gweiResolver;

    function _tldNode(string memory label) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(bytes32(0), keccak256(bytes(label))));
    }

    function setUp() public {
        bytes32 remaptoNode = NameCoder.namehash(NameCoder.ETH_NODE, keccak256("remapto"));
        bytes32 weiRemaptoEthNode = NameCoder.namehash(remaptoNode, keccak256("wei"));
        bytes32 gweiRemaptoEthNode = NameCoder.namehash(remaptoNode, keccak256("gwei"));

        weiResolver = new RemaptoResolver(_tldNode("wei"), weiRemaptoEthNode, WNS);
        gweiResolver = new RemaptoResolver(_tldNode("gwei"), gweiRemaptoEthNode, GNS);
    }

    function _isForked() internal view returns (bool) {
        uint256 codeSize;
        address target = WNS;
        assembly {
            codeSize := extcodesize(target)
        }
        return codeSize > 0;
    }

    function test_ForkResolveRossWei() public {
        if (!_isForked()) {
            console2.log("Skipping fork test (no chain state). Run with --fork-url.");
            return;
        }
        bytes memory name = NameCoder.encode("ross.wei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));

        address resolved = abi.decode(weiResolver.resolve(name, data), (address));

        bytes32 rossWeiNode = NameCoder.namehash(_tldNode("wei"), keccak256("ross"));
        address expected = INameNFT(WNS).addr(rossWeiNode);

        console2.log("resolver returned:", resolved);
        console2.log("expected:        ", expected);
        assertEq(resolved, expected);
    }

    function test_ForkResolveDonnohGwei() public {
        if (!_isForked()) {
            console2.log("Skipping fork test (no chain state). Run with --fork-url.");
            return;
        }
        bytes memory name = NameCoder.encode("donnoh.gwei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));

        address resolved = abi.decode(gweiResolver.resolve(name, data), (address));

        bytes32 donnohGweiNode = NameCoder.namehash(_tldNode("gwei"), keccak256("donnoh"));
        address expected = INameNFT(GNS).addr(donnohGweiNode);

        console2.log("resolver returned:", resolved);
        console2.log("expected:        ", expected);
        assertEq(resolved, expected);
    }

    function test_ForkResolveContenthashFreedombrowserGwei() public {
        if (!_isForked()) {
            console2.log("Skipping fork test (no chain state). Run with --fork-url.");
            return;
        }
        bytes memory name = NameCoder.encode("freedombrowser.gwei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(0xbc1c58d1, bytes32(0));

        bytes memory resolved = abi.decode(gweiResolver.resolve(name, data), (bytes));

        bytes32 fbNode = NameCoder.namehash(_tldNode("gwei"), keccak256("freedombrowser"));
        bytes memory expected = INameNFT(GNS).contenthash(fbNode);

        console2.log("resolver returned:");
        console2.logBytes(resolved);
        console2.log("expected:");
        console2.logBytes(expected);
        assertEq(resolved, expected);
    }
}

interface INameNFT {
    function addr(bytes32 node) external view returns (address);
    function contenthash(bytes32 node) external view returns (bytes memory);
}