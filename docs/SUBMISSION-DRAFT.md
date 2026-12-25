# TAIKAI Submission Draft — PerpShield

**Tracks:** Elysium main track + CoinGecko bounty (Best DeFi Protocol Powered by the CoinGecko API)
**Team:** Agung Permana (Lyso), solo lead — TAIKAI profile: [FILL AFTER REGISTER]

## Problem
Trading agents/vaults check risk off-chain against API snapshots — advisory,
racy, unenforceable by the vault contract at execution time.

## What we built
PerpShield: on-chain pre-trade guard. `PerpShieldGuard.evaluate()` reads
HyperCore mark (0x806), oracle (0x807), BBO (0x80E), position (0x813) and
margin (0x80F) via EL1Read, enforces pin freshness (0xE15 requireLive),
cross-checks CoinGecko, returns ALLOW/WARN/BLOCK + reason bitmask.
MCP server + CLI for agents; mobile web demo reading live testnet precompiles.

## How the precompile changes the app
Without EL1Read the contract cannot see HyperCore position/margin/book at
execution time. With it, risk policy is enforceable in-contract and auditable
via the `Evaluated` event pinned to a HyperCore height.

## CoinGecko evidence
Endpoint `GET /simple/price` (Analyst). Input → decision: CG price vs
HyperCore oracle; >100 bps or stale → BLOCK. Demo slider "CoinGecko price
shock" shows verdict flipping live. [FILL: Analyst key claim + endpoint log]

## Links
- Demo: https://perpshield-lyso.vercel.app
- Repo: https://github.com/agungvg/perpshield (build-window commits: docs/perpshield-demo.mp4 in repo (upload at submit))
- Video (≤3 min): docs/perpshield-demo.mp4 in repo (upload at submit)
- Deployment (testnet 99801): [FILL explorer link] · Example tx: docs/perpshield-demo.mp4 in repo (upload at submit)

## Pre-existing vs build-window work
Pre-existing (Dec 2026): guard/adapter contracts, tests, MCP/CLI, demo,
live-read evidence. Build window: testnet deployment, example transactions,
Analyst-key integration, final video. [UPDATE AT SUBMIT]

## Try it (judges, 2 minutes)
1. Open demo → live SOL verdict from testnet precompiles.
2. Tap "Reckless agent" → BLOCK with reasons. Tap "Oracle breaks" → CG_DEV BLOCK.
3. `node mcp/cli.mjs demo testnet` → same verdict from live data.
