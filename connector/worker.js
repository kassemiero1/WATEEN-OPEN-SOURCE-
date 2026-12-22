// Wateen connector for Claude: a Cloudflare Worker (free plan) that keeps the
// latest data your iPhone sends and lets Claude read it as a custom connector
// (MCP, Streamable HTTP, JSON responses). One file, no build step: paste it
// into the Cloudflare dashboard editor. Setup: connector/README.md.
//
// Needs two things set on the worker:
//   WATEEN_KEY  a variable (type Secret) with the private key from Wateen > Settings > Claude connector
//   WATEEN      a KV namespace binding
//
// Routes:
//   PUT    /sync          the app uploads its last 90 days   (Authorization: Bearer <key>)
//   DELETE /sync          the app removes everything stored  (Authorization: Bearer <key>)
//   GET    /status        last sync time                     (Authorization: Bearer <key>)
//   POST   /mcp/<key>     the connector address you add in Claude

const MAX_UPLOAD = 4 * 1024 * 1024;
const DATA_KEY = "data";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (path === "/") return text(200, "Wateen connector is running.");
    if (!env.WATEEN_KEY || env.WATEEN_KEY.length < 32) {
      return text(500, "Set WATEEN_KEY (Settings > Variables and Secrets) to the private key from Wateen.");
    }
    if (!env.WATEEN) return text(500, "Add a KV namespace binding named WATEEN (Settings > Bindings).");

    if (path === "/sync" || path === "/status") {
      const auth = request.headers.get("Authorization") || "";
      if (!(await same(auth.replace(/^Bearer\s+/i, ""), env.WATEEN_KEY))) return text(401, "Wrong key.");
      if (path === "/status" && request.method === "GET") return json(200, await status(env));
      if (path === "/sync" && (request.method === "PUT" || request.method === "POST")) return upload(request, env);
      if (path === "/sync" && request.method === "DELETE") {
        await env.WATEEN.delete(DATA_KEY);
        return json(200, { deleted: true });
      }
      return text(405, "Method not allowed.");
    }

    const m = path.match(/^\/mcp\/([^/]+)$/);
    if (m && (await same(decodeURIComponent(m[1]), env.WATEEN_KEY))) {
      if (request.method !== "POST") return new Response(null, { status: 405, headers: { Allow: "POST" } });
      return mcp(request, env);
    }
    return text(404, "Not found.");
  },
};

// ---------- Upload ----------

async function upload(request, env) {
  const body = await request.text();
  if (body.length > MAX_UPLOAD) return text(413, "Too big.");
  let data;
  try { data = JSON.parse(body); } catch { return text(400, "Not JSON."); }
  if (!data || !Array.isArray(data.days)) return text(400, "Missing days.");
  data.receivedAt = new Date().toISOString();
  await env.WATEEN.put(DATA_KEY, JSON.stringify(data));
  return json(200, { ok: true, days: data.days.length });
}

async function load(env) {
  const raw = await env.WATEEN.get(DATA_KEY);
  return raw ? JSON.parse(raw) : null;
}

async function status(env) {
  const d = await load(env);
  if (!d) return { synced: false };
  return {
    synced: true,
    generatedAt: d.generatedAt,
    receivedAt: d.receivedAt,
    appVersion: d.appVersion,
    days: d.days.length,
    from: d.days[0]?.date,
    to: d.days[d.days.length - 1]?.date,
  };
}

// ---------- MCP ----------

const INSTRUCTIONS =
  "Wateen is the person's own health app for their Whoop 5.0 band. These tools return their own synced data: " +
  "sleep, recovery, strain, steps, food, water, caffeine, workouts and journal answers per day. " +
  "Sleep stages, recovery and strain are Wateen's estimates from open methods unless marked as Whoop imports. " +
  "Start with get_health_summary. Use only the numbers returned; say when something is a guess; you are not a doctor. " +
  "Reply in the language the person writes in (Saudi dialect if they write Arabic).";

const TOOLS = [
  {
    name: "get_health_summary",
    title: "Wateen health summary",
    description:
      "The person's profile, usual HRV and heart rate, averages, and one record per day (sleep with stages, HRV and lowest heart rate, " +
      "recovery %, strain out of 21, steps, calories burned and eaten, protein, water, caffeine, workouts, journal) for the last N days, newest last.",
    inputSchema: {
      type: "object",
      properties: {
        days: { type: "integer", minimum: 1, maximum: 90, default: 7, description: "How many days back, including today." },
        include_meals: { type: "boolean", default: false, description: "Also list each meal with its time and calories." },
      },
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
  {
    name: "get_day",
    title: "One Wateen day",
    description: "Everything Wateen has for one date, including each meal, workout and journal answer.",
    inputSchema: {
      type: "object",
      properties: { date: { type: "string", description: "The date as YYYY-MM-DD. Use 'today' or 'yesterday' too." } },
      required: ["date"],
    },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
  {
    name: "get_sync_status",
    title: "Wateen sync status",
    description: "When the iPhone last sent data and which dates are available.",
    inputSchema: { type: "object", properties: {} },
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
];

async function mcp(request, env) {
  let msg;
  try { msg = await request.json(); } catch { return json(400, rpcError(null, -32700, "Parse error")); }
  const batch = Array.isArray(msg);
  const replies = [];
  for (const m of batch ? msg : [msg]) {
    const r = await handle(m, env);
    if (r) replies.push(r);
  }
  if (!replies.length) return new Response(null, { status: 202 });
  return json(200, batch ? replies : replies[0]);
}

async function handle(m, env) {
  if (!m || typeof m !== "object" || m.jsonrpc !== "2.0") return rpcError(m?.id ?? null, -32600, "Invalid request");
  const isNotification = m.id === undefined || m.id === null;
  if (isNotification) return null; // notifications/initialized and friends need no answer
  const p = m.params || {};
  try {
    switch (m.method) {
      case "initialize":
        return ok(m.id, {
          protocolVersion: p.protocolVersion || "2025-06-18",
          capabilities: { tools: { listChanged: false } },
          serverInfo: { name: "wateen", title: "Wateen", version: "1.0.0" },
          instructions: INSTRUCTIONS,
        });
      case "ping":
        return ok(m.id, {});
      case "tools/list":
        return ok(m.id, { tools: TOOLS });
      case "resources/list":
        return ok(m.id, { resources: [] });
      case "prompts/list":
        return ok(m.id, { prompts: [] });
      case "tools/call":
        return ok(m.id, await callTool(p.name, p.arguments || {}, env));
      default:
        return rpcError(m.id, -32601, "Method not found: " + m.method);
    }
  } catch (e) {
    return rpcError(m.id, -32603, String(e && e.message ? e.message : e));
  }
}

async function callTool(name, args, env) {
  const d = await load(env);
  if (name === "get_sync_status") return toolText(JSON.stringify(await status(env), null, 1));
  if (!d) return toolText("Wateen hasn't sent any data yet. Open Wateen > Settings > Claude connector and tap Sync now.", true);

  if (name === "get_health_summary") {
    const n = clamp(parseInt(args.days ?? 7, 10) || 7, 1, 90);
    const days = d.days.slice(-n).map((x) => (args.include_meals ? x : withoutMeals(x))).filter((x) => !isEmpty(x));
    const head = [
      `Synced ${d.generatedAt} (time zone ${d.timeZone}). Last ${n} days, newest last. The person reads ${d.replyLanguage}.`,
      "Profile: " + (d.profile || []).join(". ") + ".",
      ...(d.baseline || []),
      "Averages over days with data: " + averages(days),
      "Sleep, recovery and strain marked 'wateen estimate' come from open methods; 'whoop import' are Whoop's own numbers.",
    ];
    const body = days.length ? JSON.stringify(days) : "No data recorded in these days.";
    return toolText(head.join("\n") + "\n\nDays:\n" + body);
  }

  if (name === "get_day") {
    const date = resolveDate(String(args.date || ""), d.timeZone);
    const day = d.days.find((x) => x.date === date);
    if (!day || isEmpty(day)) return toolText(`Nothing recorded on ${date}. Available: ${d.days[0]?.date} to ${d.days[d.days.length - 1]?.date}.`);
    return toolText(JSON.stringify(day, null, 1));
  }

  return toolText("Unknown tool: " + name, true);
}

// ---------- Helpers ----------

function averages(days) {
  const pick = {
    "sleep (h)": (x) => x.sleep && x.sleep.asleepMin / 60,
    "HRV (ms)": (x) => x.sleep && x.sleep.hrvMs,
    "lowest HR (bpm)": (x) => x.sleep && x.sleep.lowestHR,
    "recovery (%)": (x) => x.recoveryPct,
    strain: (x) => x.strain,
    steps: (x) => x.steps,
    "food (kcal)": (x) => x.foodKcal,
    "protein (g)": (x) => x.proteinG,
    "water (ml)": (x) => x.waterMl,
    "caffeine (mg)": (x) => x.caffeineMg,
  };
  const out = [];
  for (const [label, f] of Object.entries(pick)) {
    const v = days.map(f).filter((x) => typeof x === "number" && isFinite(x));
    if (v.length) out.push(`${label} ${round(v.reduce((a, b) => a + b, 0) / v.length)} (${v.length} days)`);
  }
  return out.length ? out.join(", ") + "." : "none yet.";
}

function withoutMeals(x) {
  const { meals, ...rest } = x;
  return rest;
}

function isEmpty(x) {
  return Object.keys(x).every((k) => k === "date" || k === "weekday" || x[k] == null);
}

function resolveDate(s, tz) {
  const t = s.trim().toLowerCase();
  if (t !== "today" && t !== "yesterday") return s.trim();
  const now = new Date(Date.now() - (t === "yesterday" ? 86400000 : 0));
  return new Intl.DateTimeFormat("en-CA", { timeZone: tz || "Asia/Riyadh", year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const round = (v) => (Math.abs(v) >= 100 ? Math.round(v) : Math.round(v * 10) / 10);
const ok = (id, result) => ({ jsonrpc: "2.0", id, result });
const rpcError = (id, code, message) => ({ jsonrpc: "2.0", id, error: { code, message } });
const toolText = (t, isError = false) => ({ content: [{ type: "text", text: t }], isError });

function json(status, body) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
}
function text(status, body) {
  return new Response(body, { status, headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "no-store" } });
}

// Compares two strings without leaking how much of the key was right.
async function same(a, b) {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([crypto.subtle.digest("SHA-256", enc.encode(a)), crypto.subtle.digest("SHA-256", enc.encode(b))]);
  return crypto.subtle.timingSafeEqual(x, y);
}
