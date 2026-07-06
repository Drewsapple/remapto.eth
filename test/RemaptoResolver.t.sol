// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {RemaptoResolver} from "../src/RemaptoResolver.sol";
import {NameCoder} from "ens-contracts/utils/NameCoder.sol";

/// @dev Mock upstream that mimics the WNS/GNS NameNFT resolver interface.
///      tokenId == uint256(node), so we store records keyed by node.
contract MockUpstream {
    mapping(bytes32 => address) private _addr;
    mapping(bytes32 => mapping(uint256 => bytes)) private _coinAddr;
    mapping(bytes32 => mapping(string => string)) private _text;
    mapping(bytes32 => bytes) private _contenthash;

    function setAddr(bytes32 node, address a) external {
        _addr[node] = a;
    }

    function addr(bytes32 node) external view returns (address) {
        return _addr[node];
    }

    function addr(
        bytes32 node,
        uint256 coinType
    ) external view returns (bytes memory) {
        return _coinAddr[node][coinType];
    }

    function setAddrCoin(
        bytes32 node,
        uint256 coinType,
        bytes memory a
    ) external {
        _coinAddr[node][coinType] = a;
    }

    function text(
        bytes32 node,
        string memory key
    ) external view returns (string memory) {
        return _text[node][key];
    }

    function setText(
        bytes32 node,
        string memory key,
        string memory val
    ) external {
        _text[node][key] = val;
    }

    function contenthash(bytes32 node) external view returns (bytes memory) {
        return _contenthash[node];
    }

    function setContenthash(bytes32 node, bytes memory hash) external {
        _contenthash[node] = hash;
    }
}

contract RemaptoResolverTest is Test {
    MockUpstream upstream;
    RemaptoResolver resolver;

    function _tldNode(string memory label) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(bytes32(0), keccak256(bytes(label))));
    }

    address constant ALICE = address(0xA11CE);
    address constant BOB = address(0xB0B);

    bytes32 weiRemaptoEthNode;

    function setUp() public {
        upstream = new MockUpstream();

        bytes32 ethNode = NameCoder.ETH_NODE;
        bytes32 remaptoNode = NameCoder.namehash(ethNode, keccak256("remapto"));
        weiRemaptoEthNode = NameCoder.namehash(remaptoNode, keccak256("wei"));

        resolver = new RemaptoResolver(
            _tldNode("wei"),
            weiRemaptoEthNode,
            address(upstream)
        );
    }

    /* ---------- helpers ---------- */

    function dnsEncode(
        string memory name
    ) internal pure returns (bytes memory) {
        return NameCoder.encode(name);
    }

    function namehash(string memory name) internal pure returns (bytes32) {
        return NameCoder.namehash(NameCoder.encode(name), 0);
    }

    /* ---------- tests ---------- */

    function test_ComputeNode_SingleLabel() public {
        bytes32 expected = namehash("alice.wei");
        bytes memory name = dnsEncode("alice.wei.remapto.eth");

        upstream.setAddr(expected, ALICE);
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));
        bytes memory result = resolver.resolve(name, data);
        address decoded = abi.decode(result, (address));
        assertEq(decoded, ALICE);
    }

    function test_ComputeNode_SubName() public {
        bytes32 expected = namehash("sub.alice.wei");
        bytes memory name = dnsEncode("sub.alice.wei.remapto.eth");

        upstream.setAddr(expected, BOB);
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));
        bytes memory result = resolver.resolve(name, data);
        address decoded = abi.decode(result, (address));
        assertEq(decoded, BOB);
    }

    function test_ComputeNode_BareTld() public {
        bytes memory name = dnsEncode("wei.remapto.eth");

        upstream.setAddr(_tldNode("wei"), ALICE);
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));
        bytes memory result = resolver.resolve(name, data);
        address decoded = abi.decode(result, (address));
        assertEq(decoded, ALICE);
    }

    function test_AddrCoin() public {
        bytes32 node = namehash("alice.wei");
        upstream.setAddrCoin(node, 60, abi.encodePacked(BOB));

        bytes memory name = dnsEncode("alice.wei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(
            0xf1cb7e06,
            bytes32(0),
            uint256(60)
        );
        bytes memory result = resolver.resolve(name, data);
        bytes memory decoded = abi.decode(result, (bytes));
        assertEq(decoded, abi.encodePacked(BOB));
    }

    function test_Text() public {
        bytes32 node = namehash("alice.wei");
        upstream.setText(node, "avatar", "https://example.com/alice.png");

        bytes memory name = dnsEncode("alice.wei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(
            0x59d1d43c,
            bytes32(0),
            "avatar"
        );
        bytes memory result = resolver.resolve(name, data);
        string memory decoded = abi.decode(result, (string));
        assertEq(decoded, "https://example.com/alice.png");
    }

    function test_Contenthash() public {
        bytes32 node = namehash("alice.wei");
        bytes
            memory hash = hex"1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef";
        upstream.setContenthash(node, hash);

        bytes memory name = dnsEncode("alice.wei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(0xbc1c58d1, bytes32(0));
        bytes memory result = resolver.resolve(name, data);
        bytes memory decoded = abi.decode(result, (bytes));
        assertEq(decoded, hash);
    }

    function test_Multicall() public {
        bytes32 node = namehash("alice.wei");
        upstream.setAddr(node, ALICE);
        upstream.setText(node, "avatar", "ipfs://alice");
        upstream.setContenthash(node, hex"e3010170122000");

        bytes memory name = dnsEncode("alice.wei.remapto.eth");
        bytes[] memory calls = new bytes[](3);
        calls[0] = abi.encodeWithSelector(0x3b3b57de, bytes32(0));
        calls[1] = abi.encodeWithSelector(0x59d1d43c, bytes32(0), "avatar");
        calls[2] = abi.encodeWithSelector(0xbc1c58d1, bytes32(0));
        bytes memory data = abi.encodeWithSelector(0xac9650d8, calls);

        bytes memory result = resolver.resolve(name, data);
        bytes[] memory results = abi.decode(result, (bytes[]));

        assertEq(results.length, 3);
        assertEq(abi.decode(results[0], (address)), ALICE);
        assertEq(abi.decode(results[1], (string)), "ipfs://alice");
        assertEq(abi.decode(results[2], (bytes)), hex"e3010170122000");
    }

    function test_RevertInvalidName_WrongSuffix() public {
        bytes memory name = dnsEncode("alice.other.eth");
        bytes memory data = abi.encodeWithSelector(0x3b3b57de, bytes32(0));
        vm.expectRevert(RemaptoResolver.InvalidName.selector);
        resolver.resolve(name, data);
    }

    function test_RevertUnsupportedSelector() public {
        bytes memory name = dnsEncode("alice.wei.remapto.eth");
        bytes memory data = abi.encodeWithSelector(0xdeadbeef, bytes32(0));
        vm.expectRevert(RemaptoResolver.UnsupportedSelector.selector);
        resolver.resolve(name, data);
    }

    function test_SupportsInterface() public {
        assertTrue(resolver.supportsInterface(0x9061b923)); // IExtendedResolver
        assertTrue(resolver.supportsInterface(0x582de3e7)); // IERC7996
        assertTrue(resolver.supportsInterface(0x01ffc9a7)); // ERC-165
        assertFalse(resolver.supportsInterface(0xffffffff));
    }

    function test_SupportsFeature() public {
        assertTrue(resolver.supportsFeature(0x96b62db8)); // RESOLVE_MULTICALL
        assertFalse(resolver.supportsFeature(0xdeadbeef));
    }

    function test_ConstructorReverts() public {
        vm.expectRevert(RemaptoResolver.InvalidName.selector);
        new RemaptoResolver(_tldNode("wei"), bytes32(0), address(upstream));

        vm.expectRevert(RemaptoResolver.InvalidName.selector);
        new RemaptoResolver(_tldNode("wei"), weiRemaptoEthNode, address(0));
    }
}
