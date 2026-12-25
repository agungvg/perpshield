# PerpShield — Pitch

## Problem
AI agents and vaults are starting to trade Hyperliquid perps autonomously.
Their risk checks run off-chain against API snapshots: advisory, racy, and
impossible for a vault contract to enforce at execution time. One stale feed,
one thin book, one over-leveraged add — and the loss is real before a human sees it.

## Solution
PerpShield is an on-chain pre-trade guard on Elysium. One call —
`evaluate(user, perp, szDecimals, notional, cgPrice, cgUpdatedAt)` — reads
HyperCore mark, oracle, BBO, position and margin through EL1Read precompiles,
checks pin freshness at `0xE15`, cross-checks CoinGecko, and returns
ALLOW / WARN / BLOCK with exact reasons. Agents query it via MCP/CLI; vaults
enforce it in-contract before EL1Write. It never holds funds, never places orders.

## Why Elysium, why now
EL1Read went live in alpha on Elysium testnet on 24 Dec 2026: full HyperCore
state readable by any contract for ordinary call gas, pinned per block. That
makes enforceable risk policy possible for the first time in this ecosystem.
PerpShield is the seatbelt layer every trading agent on Elysium will need.

## Design decisions
- **Fail-closed everywhere.** Empty/stale/divergent data blocks. On mainnet
  today (precompiles not yet live) PerpShield blocks rather than guesses.
- **CoinGecko as circuit breaker**, not decoration: >100 bps divergence from
  the HyperCore oracle blocks the trade.
- **Policy per user**, sane defaults, reason bitmask for machine-readable logs.
- **No custody, no order placement** — smallest possible trust surface.

## Users & go-to-market
Agent builders (MCP tool, drop-in), vault curators (enforceable policy),
prop-AMM/market-maker teams (spread/deviation gates). Free guard → paid policy
packs, hosted keeper attestations, and risk analytics from `Evaluated` events.

## Evidence
13/13 Foundry tests · live testnet precompile reads (mark/oracle/BBO/height)
matching CoinGecko within 3.2 bps · MCP + CLI returning live ALLOW and
correct BLOCK on reckless inputs · mobile demo with break-it sliders.
