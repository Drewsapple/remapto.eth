# RemaptoResolver

ENSIP-10 extended resolver that bridges `.wei.remapto.eth` and `.gwei.remapto.eth` subnames to the live [Wei Name Service](https://github.com/z0r0z/wei-names) (WNS) and [Gwei Name Service](https://diff.gwei.domains) (GNS) contracts on Ethereum mainnet.

## Why

WNS (`.wei`) and GNS (`.gwei`) are independent name systems on mainnet. Their `NameNFT` contracts already expose ENS-compatible resolver functions (`addr`, `text`, `contenthash`) keyed by namehash. This resolver makes any `name.wei` or `name.gwei` reachable through the standard ENS resolution path as `name.wei.remapto.eth` / `name.gwei.remapto.eth`, so any wallet/app that understands ENS text fields but doesn't natively grok WNS/GNS can still address them.

No CCIP-read is needed — the WNS/GNS contracts are on mainnet and the resolver calls them directly.

## Design

- **Stateless, ownerless, non-upgradeable.** No admin, no setters, no upgrade hook. The resolver is a pure function from `(name, data) → (data)`.
- **One bytecode, two deployments.** All configuration is immutable, set at construction:
  - `tldNode` — namehash of the upstream TLD (`namehash("wei")`, `namehash("gwei")`)
  - `parentSuffix` — DNS-encoded suffix to strip (`dns("wei.remapto.eth")`, `dns("gwei.remapto.eth")`)
  - `upstream` — the upstream NameNFT contract address
- **Resolution flow:**
  1. Assert the name ends with the configured suffix. Revert otherwise.
  2. Strip the suffix. Compute the namehash of the remaining prefix starting from `tldNode`.
  3. Switch on the function selector in `data` and call the matching upstream method (`addr(bytes32)`, `addr(bytes32,uint256)`, `text(bytes32,string)`, `contenthash(bytes32)`).
- **Credibility.** Because the resolver has no admin and no state, there is no privileged role that can lie about a namehash. The upstream WNS/GNS contracts are the sole source of truth. Once the ENS subdomain fuses are burned, the resolver address is locked into the registry entry — the resolver itself cannot be swapped and the contract cannot be changed.

## Deployed Addresses (mainnet)

| Deployment | Upstream | Address |
|---|---|---|
| WNS NameNFT | `0x0000000000696760E15f265e828DB644A0c242EB` | [Etherscan](https://etherscan.io/address/0x0000000000696760E15f265e828DB644A0c242EB) |
| GNS NameNFT | `0x9D51D507BC7264d4fE8Ad1cf7Fe191933A0a81d6` | [Etherscan](https://etherscan.io/address/0x9D51D507BC7264d4fE8Ad1cf7Fe191933A0a81d6) |

RemaptoResolver deployment addresses: TBD.

## Build & Test

```bash
# Build
forge build

# Local unit tests (no RPC needed)
forge test

# Fork tests against live mainnet WNS contract
forge test --fork-url <ETH_RPC_URL> --match-contract ForkTest -vv
```

## Deploy

The deploy script accepts the TLD name and derives the constructor args:

```bash
# Dry-run (local simulation)
forge script script/Deploy.s.sol:DeployWei
forge script script/Deploy.s.sol:DeployGwei

# Live deploy (mainnet)
forge script script/Deploy.s.sol:DeployWei --rpc-url <ETH_RPC_URL> --broadcast --private-key <KEY>
forge script script/Deploy.s.sol:DeployGwei --rpc-url <ETH_RPC_URL> --broadcast --private-key <KEY>
```

After deploying, set the resolver on the ENS subdomain:
1. Call `setSubnodeRecord` on the ENS registry for `wei.remapto.eth` / `gwei.remapto.eth` with the deployed resolver address.
2. (Optional) Burn fuses via `setRecord` on the ENS name wrapper to make the subdomain immutable.

## License

MIT