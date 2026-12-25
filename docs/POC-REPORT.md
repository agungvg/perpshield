# PerpShield — PoC Report (25 Dec 2026)

## Verified live (read-only, no funds, no transactions)
Elysium testnet RPC `https://testnet-rpc.elysium.kinetiq.xyz`:
- `eth_chainId` → `0x185d9` (99801); block 38,181,753 at probe time.
- `markPx(0)` @0x806 → 617350 → $61.735 (SOL, szDecimals 2)
- `oraclePx(0)` @0x807 → 619604 → $61.9604
- `bbo(0)` @0x80E → bid $61.735 / ask $61.768 (spread 5.34 bps)
- `l1BlockNumber()` @0x809 → 827,482,525
- `position2(0x0,0)` @0x813 → decodes as Position (leverage field 3)
- `perpAssetInfo(0)` @0x80A → name "SOL"; `l2BookInfo(0)` @0x8F1 → pxDec 4, szDec 2, 109 bid / 193 ask levels
- CoinGecko `simple/price?ids=solana` → $61.98 → CG–oracle deviation 3.16 bps → **ALLOW**
- Reckless inputs (25x, $90k) via MCP → **BLOCK** (LEVERAGE, SIZE_CAP)
Raw responses: `evidence/live-rpc.json`. CORS on testnet RPC is `*`, so the
web demo reads precompiles directly from the browser.

## Verified negative (honest)
Elysium mainnet (99901, chainId `0x1863d` confirmed): same precompile reads
returned empty `0x` on 25 Dec 2026 — EL1Read not live on mainnet yet
(consistent with Kinetiq's 24 Dec testnet-alpha announcement). Adapter reverts
on empty returndata; guard BLOCKs. No mainnet transaction was sent.

## Tests
`forge test` — 13/13 pass: healthy ALLOW; BLOCK on mark/oracle deviation, wide
spread, CoinGecko divergence, stale CoinGecko, margin pressure, leverage+size,
stale pin, zero price; WARN on missing CoinGecko / margin warn; adapter
fail-closed without precompile; bps math.

## Not yet done (build window 21 Jan – 4 Feb 2027)
1. Register on TAIKAI before 21 Jan 2027 00:00 ET (05:00 UTC) — individual + team-lead form.
2. Claim hackathon CoinGecko Analyst key; set `COINGECKO_API_KEY` (current key expires 31 Dec 2026).
3. Faucet testnet HYPE, deploy adapter+guard to 99801, record `recordEvaluation` tx + explorer links.
4. Re-shoot demo video against deployed contract; submit by 4 Feb 2027 23:59 ET.
