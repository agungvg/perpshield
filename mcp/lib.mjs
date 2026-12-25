// PerpShield core: live EL1Read reads (Elysium testnet) + CoinGecko cross-check.
// No dependencies. Node >= 18 (global fetch).
export const NETWORKS = {
  testnet: { chainId: 99801, rpc: "https://testnet-rpc.elysium.kinetiq.xyz", explorer: "https://elysium.kinetiq.xyz/testnet-explorer" },
  mainnet: { chainId: 99901, rpc: "https://rpc.elysium.kinetiq.xyz", explorer: "https://elysium.kinetiq.xyz/explorer" },
};
const enc = (...vals) => "0x" + vals.map(v =>
  typeof v === "string" ? v.replace(/^0x/, "").padStart(64, "0") : BigInt(v).toString(16).padStart(64, "0")).join("");
async function rpc(url, method, params) {
  const r = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json", "User-Agent": "PerpShield/1.0" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }) });
  const j = await r.json();
  if (j.error) throw new Error(JSON.stringify(j.error));
  return j.result;
}
const words = (hex) => {
  if (!hex || hex === "0x") return [];
  const h = hex.slice(2); const out = [];
  for (let i = 0; i < h.length; i += 64) out.push(BigInt("0x" + h.slice(i, i + 64)));
  return out;
};
export async function liveMarket(network = "testnet", perp = 0) {
  const net = NETWORKS[network]; if (!net) throw new Error("unknown network");
  const call = (to, data) => rpc(net.rpc, "eth_call", [{ to, data }, "latest"]);
  const [chainId, block, mark, oracle, bbo, l1] = await Promise.all([
    rpc(net.rpc, "eth_chainId", []), rpc(net.rpc, "eth_blockNumber", []),
    call("0x0000000000000000000000000000000000000806", enc(perp)),
    call("0x0000000000000000000000000000000000000807", enc(perp)),
    call("0x000000000000000000000000000000000000080e", enc(perp)),
    call("0x0000000000000000000000000000000000000809", "0x"),
  ]);
  const bw = words(bbo);
  return { network, chainId: Number(BigInt(chainId)), elysiumBlock: Number(BigInt(block)),
    perp, markRaw: words(mark)[0]?.toString() ?? null, oracleRaw: words(oracle)[0]?.toString() ?? null,
    bidRaw: bw[0]?.toString() ?? null, askRaw: bw[1]?.toString() ?? null,
    coreHeight: words(l1)[0]?.toString() ?? null,
    precompileLive: mark !== "0x" && oracle !== "0x" };
}
export async function coinGeckoPrice(id = "solana") {
  const key = process.env.COINGECKO_API_KEY;
  const url = key
    ? `https://pro-api.coingecko.com/api/v3/simple/price?ids=${id}&vs_currencies=usd`
    : `https://api.coingecko.com/api/v3/simple/price?ids=${id}&vs_currencies=usd`;
  const r = await fetch(url, { headers: key ? { "x-cg-pro-api-key": key } : {} });
  if (!r.ok) throw new Error(`CoinGecko HTTP ${r.status} (set COINGECKO_API_KEY for Analyst plan)`);
  const j = await r.json();
  return { id, usd: j[id]?.usd ?? null, fetchedAt: Math.floor(Date.now() / 1000), source: key ? "CoinGecko Pro (Analyst)" : "CoinGecko public" };
}
export function evaluate({ markRaw, oracleRaw, bidRaw, askRaw, szDecimals = 2, cgUsd = null,
  marginUsedBps = 2000, leverage = 5, intendedNotionalUsd = 10000, policy = {} }) {
  const p = { maxMarkOracleDevBps: 50, maxSpreadBps: 30, maxCgDevBps: 100,
    maxMarginUsedBps: 8000, warnMarginUsedBps: 6000, maxLeverage: 10, maxTradeNotionalUsd: 50000, ...policy };
  const scale = 10 ** (6 - szDecimals);
  const mark = Number(markRaw) / scale, oracle = Number(oracleRaw) / scale;
  const bid = Number(bidRaw) / scale, ask = Number(askRaw) / scale;
  const reasons = []; let block = false, warn = false;
  const bps = (a, b) => b ? Math.abs(a - b) / b * 10000 : Infinity;
  if (!mark || !oracle || !bid || !ask) { reasons.push("ZERO_PRICE: precompile empty (mainnet alpha not live?)"); block = true; }
  const dev = bps(mark, oracle); if (dev > p.maxMarkOracleDevBps) { reasons.push(`MARK_ORACLE_DEV ${dev.toFixed(1)}bps > ${p.maxMarkOracleDevBps}`); block = true; }
  const spread = (ask - bid) / ((ask + bid) / 2) * 10000;
  if (spread > p.maxSpreadBps) { reasons.push(`WIDE_SPREAD ${spread.toFixed(1)}bps > ${p.maxSpreadBps}`); block = true; }
  let cgDev = null;
  if (cgUsd == null) { reasons.push("NO_COINGECKO_REFERENCE"); warn = true; }
  else { cgDev = bps(cgUsd, oracle); if (cgDev > p.maxCgDevBps) { reasons.push(`CG_DEV ${cgDev.toFixed(1)}bps > ${p.maxCgDevBps}`); block = true; } }
  if (marginUsedBps > p.maxMarginUsedBps) { reasons.push(`MARGIN_PRESSURE ${marginUsedBps}bps`); block = true; }
  else if (marginUsedBps > p.warnMarginUsedBps) { reasons.push(`MARGIN_WARN ${marginUsedBps}bps`); warn = true; }
  if (leverage > p.maxLeverage) { reasons.push(`LEVERAGE ${leverage}x > ${p.maxLeverage}x`); block = true; }
  if (intendedNotionalUsd > p.maxTradeNotionalUsd) { reasons.push(`SIZE_CAP $${intendedNotionalUsd} > $${p.maxTradeNotionalUsd}`); block = true; }
  return { verdict: block ? "BLOCK" : warn ? "WARN" : "ALLOW", reasons,
    mark, oracle, bid, ask, markOracleDevBps: +dev.toFixed(2), spreadBps: +spread.toFixed(2),
    cgDevBps: cgDev == null ? null : +cgDev.toFixed(2), policy: p };
}
