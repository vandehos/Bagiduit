# DEPLOY.md — BagiDuit deployment record (Phase 2, 27 Nov 2026)

## Status: DEPLOYED & LIVE-TESTED on QDay Aevum Testnet (chain 44005)

BagiDuit was deployed against the real tUSD8 and exercised end-to-end with
real testnet funds on 27 Nov 2026. Every figure below was read back from the
chain with `cast` after the transactions confirmed.

## Deployed contract

| Item | Value |
|---|---|
| BagiDuit | `0x05d8F18285503Fc8D522aCC2F52c6c9FFDe35eDF` |
| Explorer | https://explorer-test.qday.info/address/0x05d8F18285503Fc8D522aCC2F52c6c9FFDe35eDF |
| Deploy tx | `0x080fe938231981ce12f7db4663972d41112ca63f26a9e3c7bfafbfef7adb68c8` (block 4268517, status success) |
| Deployed from commit | `4436edf279b480af7f25644d8741663d150b66c4` |
| Token (immutable, verified via `token()`) | tUSD8 `0x456569838f1d43009A91ebA4263147Afd7233483` |
| Design check | No owner/admin by design; `splitCount()` was 0 at deploy |

The token's EIP-712 `DOMAIN_SEPARATOR()` was also verified on-chain against
a locally computed separator for `{name: "tUSD8", version: "2", chainId:
44005, verifyingContract: 0x4565…3483}` — exact match
(`0x7838e6c46f8f9874236c9747d9896552a03d22c7c3e701b198879de2cb658022`),
which is what makes the gasless signatures below valid.

## Wallets (all testnet-only, dedicated)

| Role | Address | Key custody |
|---|---|---|
| Deployer / payer / relayer / recipient #1 (70%) | `0x7A6C942fF2e0A545c04FB47f1bc3955C7070C734` | `.deployer-key`, mode 600, git-ignored, never printed |
| Demo recipient #2 (20%) | `0xa67C9A0CE16420Ad412c6C2deDF25E994b84c900` | `.demo-recipient-1.key`, mode 600, git-ignored |
| Demo recipient #3 (10%) | `0x75B1bC17b4FCdbEeec4cA10401C3d13c3181604A` | `.demo-recipient-2.key`, mode 600, git-ignored |

Funding: Hosen claimed the QDay Discord faucet to the deployer on
27 Nov 2026 → **1 tQDAY + 5 tUSD8** (verified on-chain before deploying).

**Key-handling incident (this phase, handled per Phase 1 precedent):** the
first attempt to generate the two demo-recipient keypairs captured only
`cast wallet new`'s stdout while the tool writes its output to stderr, so
that pair's material surfaced in a tool log and the key files came out
empty. Both keypairs were **discarded unused and never funded** (addresses
`0x5243…589e` and `0x1FeD…C780` — do not use), and the recipients above were
regenerated with all output redirected to a temp file inside the shell
(shredded afterwards); only their addresses ever left the shell, and each
stored keyfile was verified to derive the matching address.

## Live end-to-end test — split 0 "Warung Berkah — bagi hasil"

Recipients/shares: deployer 7000 bps, recipient #2 2000 bps, recipient #3
1000 bps.

### Path 1 — classic `approve` + `pay` (3 tUSD8)

| Step | Tx | Result |
|---|---|---|
| approve 3,000,000 | `0xf951beddfd644bb5ddd317826fc7208a4cb2ee666e915b9cc7044a684bb854a4` | status 1; allowance read back 3,000,000 |
| createSplit | `0x36c6a23827e6b7efbcaa09dc56eaf168f9c36416c2855308be0c3a4d331ab14d` | status 1; `getSplit(0)` read back creator/title/recipients/shares exactly |
| pay 3,000,000 | `0xe596552d9f69ce49a59e1b78b3a7e0198353a4a573c4760c2dbea66abe634979` | status 1; SharePaid events 2,100,000 / 600,000 / 300,000 |

Verified after `pay`: balances deployer 4,100,000 (paid 3, received 2.1
back as 70% recipient), recipient #2 600,000, recipient #3 300,000,
contract **0**; `totalReceived` 3,000,000; `paymentCount` 1; payment record
(payer, 3,000,000, timestamp) stored.

### Path 2 — gasless `payWithAuthorization` (EIP-3009, 1 tUSD8)

The deployer signed a `TransferWithAuthorization` (to = BagiDuit, value
1,000,000, validAfter 0, validBefore 1795795906, nonce
`0xf9ab41b7677e39901baca9c9bfd5665a78f49047b6555433465414f24386d44e`)
off-chain; the same wallet submitted it as relayer. The call was simulated
with `eth_call` first (returned success) before broadcasting.

| Step | Tx | Result |
|---|---|---|
| payWithAuthorization 1,000,000 | `0xf821b4b8430b5bb42459bd9a7b38acc22f8b083b9684fc8b487c54f2a1449daf` | status 1; AuthorizationUsed event consumed the nonce; distributions 700,000 / 200,000 / 100,000 |

Verified after: `authorizationState(deployer, nonce)` = **true** (single
use enforced by the token), allowance back to 0.

### Final balances (read back on-chain)

| Account | tUSD8 |
|---|---|
| Deployer | 3,800,000 (3.8) — paid 4 gross, received 2.8 back as 70% recipient |
| Recipient #2 | 800,000 (0.8) |
| Recipient #3 | 400,000 (0.4) |
| BagiDuit contract | 0 |

Sum = 5.0 tUSD8 — every unit of the faucet claim is accounted for.
Split 0 final state: `totalReceived` 4,000,000, `paymentCount` 2, both
payment records stored. Deployer tQDAY left ≈ 0.999999999983479848
(total gas for deploy + 4 test transactions ≈ 1.7e-11 tQDAY at ~1 gwei).

## Web UI status

`web/config.js` now points `bagiDuitAddress` at the deployed contract
(placeholder removed, warning banner no longer triggers). The UI reads
split 0 and its settlement history from chain 44005.

## Phase 1 history (kept for the record)

- Contract + 19-test Foundry suite built and proven locally; deploy script
  proven end-to-end on a local anvil chain (mock tUSD8) and simulated
  against the real Aevum RPC (gas estimate 1,604,375).
- Deployment was blocked in Phase 1 solely by funding: the web faucet is
  Cloudflare-Turnstile-gated (programmatic claims returned 403
  `captcha verification failed`) and the fresh deployer held 0 tQDAY, so
  the Phase 1 broadcast was rejected with `insufficient funds`. The stale
  unfinished broadcast file from that attempt was archived with
  `forge script --start-fresh` before the successful Phase 2 broadcast.
- An early Phase 1 keypair was likewise discarded unused after its
  material surfaced in a tool log; it was never funded and is not used
  anywhere.
