#!/usr/bin/env node
import { liveMarket, coinGeckoPrice, evaluate } from "./lib.mjs";
const [cmd = "demo", network = "testnet"] = process.argv.slice(2);
if (cmd === "market") console.log(JSON.stringify(await liveMarket(network), null, 2));
else if (cmd === "demo") {
  const m = await liveMarket(network, 0);
  let cg = null; try { cg = await coinGeckoPrice("solana"); } catch (e) { console.error("CoinGecko:", e.message); }
  console.log(JSON.stringify({ market: m, coinGecko: cg,
    evaluation: evaluate({ ...m, szDecimals: 2, cgUsd: cg?.usd ?? null }) }, null, 2));
} else { console.error("usage: cli.mjs [demo|market] [testnet|mainnet]"); process.exit(1); }
