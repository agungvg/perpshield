# PerpShield demo video script (~2 min, TTS + captions)
1. PerpShield. Should your agent trade right now? A pre-trade risk guard for Hyperliquid agents, on Elysium.
2. The problem: risk checks run off-chain. Agents trust API snapshots, and vaults cannot enforce policy at execution time. One stale feed, one thin book, one over-leveraged add, and the loss is real.
3. The precompile changes that. E L one Read serves HyperCore state inside the contract: mark, oracle, best bid and ask, position, margin, and pin freshness.
4. PerpShield returns one verdict: allow, warn, or block, with exact reasons. It fails closed on a stale pin, wide spread, price deviation, margin pressure, leverage, or size breach.
5. CoinGecko is the independent circuit breaker. If CoinGecko and the HyperCore oracle diverge by more than one hundred basis points, the trade blocks. Live on testnet: CoinGecko sixty-one ninety-eight, oracle sixty-one ninety-six. Three basis points. Allow.
6. Agents call PerpShield through M C P or the C L I. Vaults enforce it in contract. Thirteen of thirteen Foundry tests pass, with live testnet evidence and no custody. PerpShield: the seatbelt for Elysium trading agents.
