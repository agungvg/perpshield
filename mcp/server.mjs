#!/usr/bin/env node
// Minimal MCP stdio server (JSON-RPC 2.0, newline-delimited). No dependencies.
import { createInterface } from "node:readline";
import { liveMarket, coinGeckoPrice, evaluate } from "./lib.mjs";
const tools = [
  { name: "live_market", description: "Read HyperCore mark/oracle/BBO/core height via Elysium EL1Read precompiles (testnet live alpha; mainnet fails closed).",
    inputSchema: { type: "object", properties: { network: { type: "string", enum: ["testnet", "mainnet"] }, perp: { type: "number" } } } },
  { name: "evaluate_trade", description: "PerpShield pre-trade verdict (ALLOW/WARN/BLOCK + reasons) from live EL1Read data cross-checked with CoinGecko.",
    inputSchema: { type: "object", properties: { network: { type: "string" }, perp: { type: "number" }, szDecimals: { type: "number" },
      coinGeckoId: { type: "string" }, marginUsedBps: { type: "number" }, leverage: { type: "number" }, intendedNotionalUsd: { type: "number" } } } },
];
async function callTool(name, a = {}) {
  if (name === "live_market") return liveMarket(a.network ?? "testnet", a.perp ?? 0);
  if (name === "evaluate_trade") {
    const m = await liveMarket(a.network ?? "testnet", a.perp ?? 0);
    let cg = null; try { cg = await coinGeckoPrice(a.coinGeckoId ?? "solana"); } catch (e) { cg = { error: e.message }; }
    return { market: m, coinGecko: cg, evaluation: evaluate({ ...m, szDecimals: a.szDecimals ?? 2,
      cgUsd: cg?.usd ?? null, marginUsedBps: a.marginUsedBps, leverage: a.leverage, intendedNotionalUsd: a.intendedNotionalUsd }) };
  }
  throw new Error("unknown tool " + name);
}
const rl = createInterface({ input: process.stdin });
rl.on("line", async (line) => {
  if (!line.trim()) return;
  const req = JSON.parse(line);
  const send = (result) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id: req.id, result }) + "\n");
  try {
    if (req.method === "initialize") send({ protocolVersion: "2024-11-05", capabilities: { tools: {} },
      serverInfo: { name: "perpshield", version: "1.0.0" } });
    else if (req.method === "tools/list") send({ tools });
    else if (req.method === "tools/call") {
      const out = await callTool(req.params.name, req.params.arguments);
      send({ content: [{ type: "text", text: JSON.stringify(out, null, 2) }] });
    } else if (req.id !== undefined) send({});
  } catch (e) {
    process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id: req.id, error: { code: -32000, message: e.message } }) + "\n");
  }
});
