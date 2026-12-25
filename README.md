# PerpShield

**Pre-trade risk guard for Hyperliquid agents, on Elysium.**

![PerpShield](docs/logo.png)

PerpShield answers one question before an AI agent or vault trades a Hyperliquid
perp from Elysium: *may this account open or add this trade right now — and if
not, exactly why?*

It reads live HyperCore state **inside the contract** through Elysium EL1Read
precompiles (mark `0x806`, oracle `0x807`, BBO `0x80E`, position `0x813`,
margin `0x80F`, freshness `0xE15`), cross-checks an attested CoinGecko
reference price, and returns **ALLOW / WARN / BLOCK** with a reason bitmask.
Fail-closed: stale pin, empty precompile, wide spread, mark/oracle or
CoinGecko/oracle divergence, margin pressure, leverage or size breach all block.

## Why this needs a precompile
Without EL1Read, risk checks live off-chain against an API snapshot; the vault
contract cannot verify position, margin or book at execution time. With
EL1Read the guard reads the same HyperCore state the trade will hit, pinned to
a HyperCore height — enforceable by vaults, auditable from the `Evaluated` event.

## CoinGecko bounty integration
CoinGecko is the independent reference. Endpoint: `GET /simple/price?ids=<id>&vs_currencies=usd`
(Analyst plan via `COINGECKO_API_KEY`, public fallback for the demo). The price
drives a hard gate: divergence from the HyperCore oracle beyond 100 bps (or a
stale CoinGecko timestamp) BLOCKS the trade. Change the input and the verdict
changes — try the "CoinGecko price shock" slider in the demo.

## Live
- Demo: https://perpshield-lyso.vercel.app
- Repo: https://github.com/agungvg/perpshield

## Quick start
```bash
forge test -vv                 # 13 tests
node mcp/cli.mjs demo testnet  # live EL1Read + CoinGecko verdict
node mcp/server.mjs            # MCP stdio: live_market, evaluate_trade
```
Deploy (testnet, inside build window):
```bash
forge script script/Deploy.s.sol --rpc-url https://testnet-rpc.elysium.kinetiq.xyz --broadcast --private-key $DEPLOYER_KEY
```

## Honest status (25 Dec 2026)
- EL1Read **live in alpha on Elysium testnet (99801)** — verified by direct
  `eth_call` to `0x806/0x807/0x80E/0x809/0x813` (see `evidence/live-rpc.json`).
  SOL perp (testnet index 0): mark $61.735, oracle $61.9604, CoinGecko $61.98 → ALLOW.
- Same reads returned empty `0x` on **mainnet (99901)** that day. PerpShield
  fails closed there by design; no mainnet funds or transactions were used.
- Contracts are built and tested; testnet deployment + example transaction are
  scheduled inside the hackathon build window (21 Jan – 4 Feb 2027), as the
  rules require separating pre-existing work from build-window work.
- `MockEL1Read` is a labelled test double, not a precompile.

## Layout
`src/PerpShieldGuard.sol` policy engine · `src/EL1ReadAdapter.sol` selectorless
precompile calls · `test/` Foundry suite · `mcp/` CLI + MCP server ·
`web/index.html` live demo · `docs/` pitch, PoC report, submission draft, video.

MIT · Built by Agung Permana (Lyso) for the Elysium Precompiles Hackathon
(main track + CoinGecko bounty).
