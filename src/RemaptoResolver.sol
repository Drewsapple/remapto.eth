// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {NameCoder} from "ens-contracts/utils/NameCoder.sol";

interface IUpstream {
    function addr(bytes32 node) external view returns (address);
    function addr(
        bytes32 node,
        uint256 coinType
    ) external view returns (bytes memory);
    function text(
        bytes32 node,
        string memory key
    ) external view returns (string memory);
    function contenthash(bytes32 node) external view returns (bytes memory);
}

/// @title RemaptoResolver
/// @notice ENSIP-10 extended resolver that bridges ENS subnames to an
///         upstream name system (WNS / GNS) whose tokenId == namehash.
/// @dev    Stateless, ownerless, non-upgradeable. All configuration is
///         immutable and set at construction. The same bytecode serves
///         both .wei and .gwei deployments.
contract RemaptoResolver {
    /* ---------- immutables ---------- */

    bytes32 public immutable tldNode;
    bytes32 public immutable parentSuffixNode;
    address public immutable upstream;

    /* ---------- constants ---------- */

    // IExtendedResolver (ENSIP-10)
    bytes4 private constant IEXTENDED_RESOLVER = 0x9061b923;
    // IERC7996 (ENSIP-22 / EIP-7996)
    bytes4 private constant IERC7996 = 0x582de3e7;
    // ERC-165
    bytes4 private constant ERC165 = 0x01ffc9a7;
    // eth.ens.resolver.extended.multicall (ENSIP-22 feature)
    bytes4 private constant RESOLVE_MULTICALL = 0x96b62db8;
    // Resolver function selectors
    bytes4 private constant SEL_ADDR = 0x3b3b57de; // addr(bytes32)
    bytes4 private constant SEL_ADDR_COIN = 0xf1cb7e06; // addr(bytes32,uint256)
    bytes4 private constant SEL_TEXT = 0x59d1d43c; // text(bytes32,string)
    bytes4 private constant SEL_CONTENTHASH = 0xbc1c58d1; // contenthash(bytes32)
    // multicall(bytes[])
    bytes4 private constant SEL_MULTICALL = 0xac9650d8;

    /* ---------- errors ---------- */

    error InvalidName();
    error UnsupportedSelector();

    /* ---------- constructor ---------- */

    /// @param _tldNode           namehash of the upstream TLD (e.g. namehash("wei"))
    /// @param _parentSuffixNode  namehash of the ENS parent suffix (e.g. namehash("wei.remapto.eth"))
    /// @param _upstream          address of the upstream NameNFT contract
    constructor(
        bytes32 _tldNode,
        bytes32 _parentSuffixNode,
        address _upstream
    ) {
        if (_parentSuffixNode == bytes32(0)) revert InvalidName();
        if (_upstream == address(0)) revert InvalidName();
        tldNode = _tldNode;
        parentSuffixNode = _parentSuffixNode;
        upstream = _upstream;
    }

    /* ---------- ENSIP-10 ---------- */

    function resolve(
        bytes calldata name,
        bytes calldata data
    ) external view returns (bytes memory) {
        bytes4 selector = bytes4(data[:4]);

        // Multicall: decode inner calls and resolve each for the same name.
        if (selector == SEL_MULTICALL) {
            bytes[] memory calls = abi.decode(data[4:], (bytes[]));
            bytes[] memory results = new bytes[](calls.length);
            for (uint256 i = 0; i < calls.length; i++) {
                results[i] = this._resolveSingle(name, calls[i]);
            }
            return abi.encode(results);
        }

        return _resolveSingle(name, data);
    }

    /// @dev Internal single-call resolution. Exposed externally as
    ///      `_resolveSingle` so `resolve()` can call it within a multicall
    ///      loop without duplicating the namehash computation logic.
    ///      Not part of any public interface — only callable via `resolve()`.
    function _resolveSingle(
        bytes calldata name,
        bytes calldata data
    ) public view returns (bytes memory) {
        bytes32 node = _computeNode(name);
        bytes4 selector = bytes4(data[:4]);

        if (selector == SEL_ADDR) {
            return abi.encode(IUpstream(upstream).addr(node));
        } else if (selector == SEL_ADDR_COIN) {
            (, uint256 coinType) = abi.decode(data[4:], (bytes32, uint256));
            return abi.encode(IUpstream(upstream).addr(node, coinType));
        } else if (selector == SEL_TEXT) {
            (, string memory key) = abi.decode(data[4:], (bytes32, string));
            return abi.encode(IUpstream(upstream).text(node, key));
        } else if (selector == SEL_CONTENTHASH) {
            return abi.encode(IUpstream(upstream).contenthash(node));
        }
        revert UnsupportedSelector();
    }

    /* ---------- ERC-165 / ENSIP-22 ---------- */

    function supportsInterface(
        bytes4 interfaceId
    ) external pure returns (bool) {
        return
            interfaceId == IEXTENDED_RESOLVER ||
            interfaceId == IERC7996 ||
            interfaceId == ERC165;
    }

    /// @notice ENSIP-22 contract features.
    /// @dev    We support `eth.ens.resolver.extended.multicall` (0x96b62db8).
    function supportsFeature(bytes4 featureId) external pure returns (bool) {
        return featureId == RESOLVE_MULTICALL;
    }

    /* ---------- internals ---------- */

    /// @notice Strip the configured parent suffix from `name`, then compute
    ///         the namehash of the remaining prefix starting from `tldNode`.
    /// @dev    Uses NameCoder.matchSuffix to find where the suffix begins
    ///         (matchOffset), then walks the prefix labels right-to-left
    ///         (closest to TLD first) from `tldNode` using prevLabel.
    function _computeNode(
        bytes calldata name
    ) internal view returns (bytes32 node) {
        bytes memory nameMem = name; // copy to memory for NameCoder (takes bytes memory)
        (bool matched, , , uint256 matchOffset) = NameCoder.matchSuffix(
            nameMem,
            0,
            parentSuffixNode
        );
        if (!matched) revert InvalidName();

        // Walk the prefix labels right-to-left (closest to TLD first).
        // namehash requires processing labels from the TLD outward, so we
        // start at matchOffset and walk backwards to 0.
        node = tldNode;
        uint256 offset = matchOffset;
        while (offset > 0) {
            uint256 prevOffset = NameCoder.prevLabel(nameMem, offset);
            (bytes32 labelHash, ) = NameCoder.readLabel(nameMem, prevOffset);
            node = NameCoder.namehash(node, labelHash);
            offset = prevOffset;
        }
    }
}
