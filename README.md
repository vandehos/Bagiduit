# BagiDuit — Split-Payment Links for tUSD8

**BagiDuit** (Indonesian for "share the money") turns one payment link into an
instant multi-way settlement. A merchant, creator, or group creates a *split*
— a set of 2–10 recipients with percentage shares — and shares a single link.
Whoever opens the link pays tUSD8 once; the BagiDuit contract distributes the
full amount pro-rata to every recipient **in the same transaction**. No
custody, no manual forwarding, no spreadsheet reconciliation.

Built for the **Aevum Builder Challenge #1** (DoraHacks) on the QDay Aevum
Testnet, settling in the official **tUSD8** stablecoin.

## Features

- **Split links** — `createSplit(recipients, sharesBps, title)` creates a
  payable split; share the `?split=<id>` link with any payer.
- **Instant pro-rata settlement** — every payment is split on-chain
  immediately. Rounding dust always goes to the first recipient, so the
  distributed total equals the paid amount *exactly*, every time.
- **Gasless payments (EIP-3009)** — tUSD8 supports `transferWithAuthorization`,
  so a payer can settle by only *signing* an authorization in their wallet:
  no prior `approve`, no gas token needed, no transaction from the payer.
  Anyone (a relayer, the merchant, this UI) can submit the signature.
- **Classic path too** — plain `approve` + `pay` for wallets that prefer it.
- **On-chain accounting** — every settlement is recorded (payer, amount,
  timestamp) and readable via `getSplit` / `getRecentPayments`; the dashboard
  renders splits and settlement history with explorer links.
- **No admin, no custody** — the contract has no owner and no withdrawal
  function; funds pass through atomically inside one transaction. The token
  address is immutable.

## Why it matters

Group payments are everywhere in everyday commerce — a coffee stall splitting
daily revenue with its bean supplier and a savings pocket, roommates sharing
rent, a small team splitting client payments. Today that means one person
receives everything and forwards shares manually: slow, error-prone, and
opaque. BagiDuit makes the split itself the payment destination, with a
public, verifiable settlement trail — merchant tooling and payables in one
primitive.

## Architecture

```
                 ┌────────────┐   approve + pay    ┌──────────────┐
   Payer ────────┤  Web UI    ├───────────────────►│              │
   (wallet)      │ (static)   │   sign EIP-3009    │  BagiDuit    │──► Recipient 1 (share + dust)
                 │            ├───────────────────►│  (Aevum      │──► Recipient 2 (share)
   Relayer ──────┤ payWithAuth│   submits signed   │   testnet)   │──► …
   (anyone)      └────────────┘   authorization    └──────────────┘──► Recipient N (share)
                                          │  pulls tUSD8 via transferFrom /
                                          ▼  transferWithAuthorization
                                    tUSD8 0x456569838f1d43009A91ebA4263147Afd7233483
```

- `src/BagiDuit.sol` — the whole protocol: split registry, both payment
  paths, settlement engine, payment history views. Self-contained: the
  reentrancy guard and safe-transfer helpers are implemented in-file
  (semantics modeled on the well-known OpenZeppelin patterns — see Credits).
- `script/Deploy.s.sol` — deployment script (reads the deployer key from an
  environment variable; the key itself is never committed or printed).
- `test/` — Foundry suite (19 tests) incl. a faithful tUSD8 mock with
  EIP-2612 permit + EIP-3009, distribution-math/dust cases, authorization
  replay/expiry/wrong-signer cases, and a malicious-token reentrancy test.
- `web/` — dependency-light static UI (ethers.js v6 via CDN): connect wallet
  on chain 44005, create splits, pay via either path, browse settlements.
  All deployment-specific values live in `web/config.js`.

Security notes: every state-changing entry point is reentrancy-guarded;
token movements use SafeERC20-style checked calls; shares are validated to
total exactly 10,000 bps with 2–10 non-zero recipients; EIP-3009 nonces are
consumed by the token itself, making signed authorizations single-use.

## Network & token

| Item | Value |
|---|---|
| Network | QDay Aevum Testnet |
| Chain ID | 44005 |
| RPC | https://rpc-test.qday.info |
| Explorer | https://explorer-test.qday.info |
| Gas token | tQDAY (≈1 gwei) |
| EVM version | Shanghai (no Cancun opcodes) |
| Token | tUSD8 — `0x456569838f1d43009A91ebA4263147Afd7233483` (6 decimals, EIP-2612 + EIP-3009) |

## Deployed contracts

Deployed live on QDay Aevum Testnet on 27 Nov 2026 and exercised end-to-end
with real tUSD8 (see `DEPLOY.md` for the full record with verification).

- BagiDuit: `0x05d8F18285503Fc8D522aCC2F52c6c9FFDe35eDF` — explorer:
  https://explorer-test.qday.info/address/0x05d8F18285503Fc8D522aCC2F52c6c9FFDe35eDF
- Deploy tx:
  https://explorer-test.qday.info/tx/0x080fe938231981ce12f7db4663972d41112ca63f26a9e3c7bfafbfef7adb68c8
- Deployed from commit: `4436edf279b480af7f25644d8741663d150b66c4`
- Proof transactions (demo split "Warung Berkah — bagi hasil", id 0,
  70/20/10 across three recipients):
  - createSplit:
    https://explorer-test.qday.info/tx/0x36c6a23827e6b7efbcaa09dc56eaf168f9c36416c2855308be0c3a4d331ab14d
  - `pay` 3 tUSD8 (approve + transferFrom path):
    https://explorer-test.qday.info/tx/0xe596552d9f69ce49a59e1b78b3a7e0198353a4a573c4760c2dbea66abe634979
  - `payWithAuthorization` 1 tUSD8 (gasless EIP-3009 path):
    https://explorer-test.qday.info/tx/0xf821b4b8430b5bb42459bd9a7b38acc22f8b083b9684fc8b487c54f2a1449daf
- Demo video: `bagiduit-demo.mp4` (di folder `demo/` repo ini; ±3 menit, narasi Bahasa Indonesia)
- Live demo: the `web/` folder in this repo, served statically (it reads the
  deployed contract above on chain 44005)

## Run it locally

Prerequisites: [Foundry](https://book.getfoundry.sh/) (`forge`, `cast`).

```bash
# 1. Test suite (19 tests: creation rules, distribution math + dust,
#    EIP-3009 path, replay/expiry, reentrancy)
forge test

# 2. Optional end-to-end rehearsal on a local chain
anvil &
forge create test/mocks/MockTUSD8.sol:MockTUSD8 --rpc-url http://127.0.0.1:8545 \
  --private-key <anvil-dev-key> --broadcast   # note the mock address
DEPLOYER_PRIVATE_KEY=<anvil-dev-key> TUSD8_ADDRESS=<mock-address> \
  forge script script/Deploy.s.sol:DeployBagiDuit \
  --rpc-url http://127.0.0.1:8545 --broadcast

# 3. Web UI (static — any static server works)
python3 -m http.server 8000 --directory web
# open http://localhost:8000  (set the contract address in web/config.js)
```

## Deploy to Aevum testnet

```bash
# The deployer key lives in a local mode-600 keyfile that is git-ignored;
# the shell reads it into an env var — it is never typed or printed.
DEPLOYER_PRIVATE_KEY=$(cat .deployer-key) \
TUSD8_ADDRESS=0x456569838f1d43009A91ebA4263147Afd7233483 \
forge script script/Deploy.s.sol:DeployBagiDuit \
  --rpc-url https://rpc-test.qday.info --broadcast
```

Then put the deployed address into `web/config.js` and into the "Deployed
contracts" section above.

## Credits

- Built for the [Aevum Builder Challenge #1](https://dorahacks.io/hackathon/qday)
  by QDay. Network parameters, token addresses, and submission requirements
  follow the official challenge docs and the
  [aevum-starter-kit](https://github.com/qday-io/aevum-starter-kit)
  (referenced for chain/token facts; all BagiDuit code in this repository was
  written from scratch during the challenge period — the starter kit's
  example contracts are not used).
- The safe-transfer and reentrancy-guard patterns implemented in
  `src/BagiDuit.sol` follow the semantics popularized by
  [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts)
  (MIT).
- AI tools were used to assist development, as expressly permitted by the
  challenge rules.

## License

MIT — see [LICENSE](LICENSE).
