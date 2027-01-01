# Dow Protocol Contracts

Smart contracts for [Dow Protocol](https://dowprotocol.com), an on-chain
e-commerce RWA financing platform: stablecoin vaults fund short-term working
capital for cross-border merchants, with epoch-based subscription, yield
settlement, maturity redemption, and reviewed early withdrawal.

- App: https://app.dowprotocol.com
- Documentation: https://dowprotocol.gitbook.io/documentations
- Audit reports: https://github.com/dowprotocol/audit
- Security policy: see [SECURITY.md](./SECURITY.md)

## Layout

All sources live under `contracts/` (Solidity `^0.8.20`, OpenZeppelin Contracts).

| Path | Purpose |
| --- | --- |
| `contracts/Vault.sol` | Main vault: deposits, positions, auto-roll, strategy lending |
| `contracts/RedeemVault.sol` | Maturity claims, yield claims, early-withdraw claims |
| `contracts/EarlyWithdrawReview.sol` | Review flow and funding for early-withdraw requests |
| `contracts/EpochManager.sol` | Epoch lifecycle and settlement (APY / bad debt) |
| `contracts/VaultConfig.sol`, `contracts/DowConfig.sol` | Vault and protocol configuration |
| `contracts/VaultStore.sol`, `contracts/EpochManagerStore.sol`, `contracts/VaultConfigStore.sol` | Storage contracts, separated from logic |
| `contracts/VaultDRT.sol` | Epoch share token (DRT) |
| `contracts/VaultActivityLogger.sol` | User activity / reward accounting |
| `contracts/factory/` | `VaultFactory` and per-component deployers |
| `contracts/simple-vault/` | Earlier simple vault (deposit + role-reviewed withdraw) |
| `contracts/timelock/TimeLock.sol` | Timelock wrapper |
| `contracts/Errors.sol` | Shared custom errors |

Logic contracts write through their `*Store` counterparts (`onlyLogic`), so
storage can survive logic upgrades; keep that boundary in mind when reviewing
access control.

## Building

The sources import `@openzeppelin/contracts/...`. With Foundry:

```bash
forge install OpenZeppelin/openzeppelin-contracts
forge build
```

`foundry.toml` enables `via_ir` + optimizer: `RedeemVault` and
`EarlyWithdrawReview` otherwise fail with "stack too deep". A full build
takes a couple of minutes.

## Security

Please do not open public issues for vulnerabilities. See
[SECURITY.md](./SECURITY.md) for the private reporting route.
