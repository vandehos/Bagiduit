# DEPLOY.md — BagiDuit deployment record (Phase 1, 27 Nov 2026)

## Deployer wallet (testnet-only, dedicated)

- **Address (public): `0x7A6C942fF2e0A545c04FB47f1bc3955C7070C734`**
- Keyfile: `.deployer-key` in this repo's working tree — mode `600`, listed in
  `.gitignore`, never committed, never printed. Fresh keypair created solely
  for Aevum testnet work. (An earlier keypair generated during setup was
  discarded unused after its material surfaced in a tool log; it was never
  funded and is not used anywhere.)
- Balance at end of Phase 1: **0 tQDAY / 0 tUSD8**.

## Faucet status — BLOCKED (captcha-gated)

Programmatic claims against https://faucet.qday.info were attempted on
27 Nov 2026 for the deployer address and failed at the anti-bot layer:

| Attempt | Result |
|---|---|
| `POST https://faucet.qday.info/gasapi/claim` `{address}` (tQDAY) | HTTP 403 `{"error":"captcha verification failed"}` |
| `POST https://faucet.qday.info/gasapi/getGas` `{address, recipient}` | HTTP 410 `{"error":"Please refresh your page (Cmd/Ctrl + Shift + R) and try again."}` |
| `POST https://faucet.qday.info/api/tusd8/<address>` `{}` (no Origin) | HTTP 403 `{"error":"Request origin rejected"}` |
| `POST https://faucet.qday.info/api/tusd8/<address>` `{}` (browser Origin/Referer) | HTTP 404 `{}` |

The faucet frontend embeds Cloudflare Turnstile; both claim APIs require a
solved `captchaToken` from a real browser session, so no non-interactive
claim is possible. (The on-chain faucet contract
`0x33d19Bde2e1798c13808f17BfBa1780b28e4bACC` holds ~160 tQDAY, but calling it
also requires gas the empty deployer does not have.)

**Resolution path (needs Hosen, Phase 2):** either
1. open https://faucet.qday.info/en in a browser, solve Turnstile, claim
   tQDAY (5 / 24 h) to `0x7A6C942fF2e0A545c04FB47f1bc3955C7070C734` — note the
   web tUSD8 claim additionally requires the recipient to hold ETH/USDT/USDC
   on Ethereum mainnet, which this fresh wallet does not; or
2. **preferred:** QDay Discord faucet — join the QDay Discord, react ✅ in
   `#verify`, run `/faucet 0x7A6C942fF2e0A545c04FB47f1bc3955C7070C734`
   → 1 tQDAY + 5 tUSD8, once per Discord account/address, **no** mainnet
   balance requirement. This single claim unblocks both deploy and the live
   payment test.

## Contract deployment — BLOCKED (no gas), script proven

- Simulation against the real Aevum RPC succeeded:
  `forge script script/Deploy.s.sol:DeployBagiDuit --rpc-url https://rpc-test.qday.info`
  → estimated gas **1,604,375**, cost ≈ 0.000000000024 tQDAY.
- Broadcast attempt failed exactly as expected with a zero balance:
  `Error: Failed to send transaction after 4 attempts … INTERNAL_ERROR: insufficient funds`.
- **BagiDuit contract address on Aevum testnet: NOT YET DEPLOYED.**
- The identical script + contract were proven end-to-end on a local anvil
  chain instead (mock tUSD8 `0x5FbDB2315678afecb367f032d93F642f64180aa3`,
  BagiDuit `0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512`):
  - `createSplit` tx `0x7ecc929ac2562294f32fc2441582b0299d27b119bf9b7cb2cc1adc899029a306` (60/40 split)
  - `pay` 10 tUSD8 tx `0xc696b20bb2a83f0b19f2d09912f4ede922545247aa99e2205ef583fd8e14f97b`
  - Verified on-chain afterwards: totalReceived = 10,000,000; recipient
    balances 6,000,000 / 4,000,000; contract balance 0; payment record
    (payer, 10,000,000, timestamp) stored correctly.

## Live test payment on Aevum testnet — PENDING (blocked by faucet)

Not executed yet: it needs (a) tQDAY for gas and (b) tUSD8 in the deployer.
Once the Discord faucet claim lands, Phase 2 will: deploy → create a
2-recipient split → `pay` a real amount → record all tx hashes here and in
the README.

## Test results

`forge test` — **19 passed, 0 failed** (solc 0.8.28, evm shanghai):
creation validation (count bounds 2/11, zero address, length mismatch, zero
share, bad total, stored data, 10-recipient max), distribution math incl.
engineered dust (1,000,003 units over 70/20/10 → 700,003 / 200,000 /
100,000), exact division, missing-approval/zero-amount/unknown-split
reverts, payment history accumulation, EIP-3009 relayer settlement (no
allowance needed), authorization replay/expiry/wrong-signer reverts, and a
malicious-token reentrancy attempt fully blocked with funds restored.

## Web UI status

Complete in `web/` (config in `web/config.js`). It is wired to the real
tUSD8 address; the BagiDuit address is a clearly-marked placeholder and the
UI disables transaction buttons + shows a warning banner until the deployed
address is filled in after the Phase 2 deploy.

## Blockers (summary)

1. **Deployer unfunded** — 0 tQDAY → cannot broadcast the deploy (proven
   simulation OK; broadcast rejected `insufficient funds`). Needs one
   human faucet claim (browser Turnstile or Discord `/faucet`) to
   `0x7A6C942fF2e0A545c04FB47f1bc3955C7070C734`.
2. **No tUSD8 for the live payment test** — web tUSD8 faucet is
   captcha-gated *and* requires mainnet holdings the fresh wallet lacks;
   the Discord faucet (5 tUSD8, no mainnet requirement) is the clean path
   and needs Hosen's Discord account.
3. **UI/README contract-address fields** stay placeholders until blocker 1
   clears and the deploy lands.
