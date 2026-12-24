// Serves the panel against a stand-in API with made-up flags, under the same CSP and headers the
// Worker sends (packages/backend/platform/src/admin-fetch.ts), to look at the design without a
// backend.
//
//   node scripts/stand-in.mjs [--port 4800] [--stage dev|prod] [--slow 1500] [--fail] [--conflict]
//                             [--empty] [--fail-writes] [--dist <dir>]
//
// --slow delays every API answer, --fail answers 500 to the flag list and the analytics reads,
// --conflict answers 409 to every save, --empty lists no flags and no events, --fail-writes
// answers 503 to the App Review actions (stand-in-records.mjs), --dist serves a
// build made elsewhere instead of building. The analytics pages get the Worker's own builders
// over the seed's made-up pairs (scripts/stand-in-analytics.ts).
import { createServer } from "node:http";
import { mkdtemp, readFile, stat } from "node:fs/promises";
import { tmpdir } from "node:os";
import { extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { build, createServer as createViteServer } from "vite";
import { answerShop, serveShopArt } from "./stand-in-shop.mjs";
import { answer as answerOperations } from "./stand-in-operations.mjs";
import { answer as answerRecords } from "./stand-in-records.mjs";

const { values: options } = parseArgs({
  options: {
    port: { type: "string", default: "4800" },
    stage: { type: "string", default: "dev" },
    slow: { type: "string", default: "0" },
    fail: { type: "boolean", default: false },
    conflict: { type: "boolean", default: false },
    empty: { type: "boolean", default: false },
    "fail-writes": { type: "boolean", default: false },
    dist: { type: "string" },
  },
});

const root = fileURLToPath(new URL("../", import.meta.url));
const base = "/admin/";

// The Worker's policy, kept word for word; a page that works here works behind Access.
const securityHeaders = {
  "content-security-policy": [
    "default-src 'none'",
    "script-src 'self'",
    "style-src 'self'",
    "connect-src 'self'",
    "img-src 'self' data:",
    "base-uri 'none'",
    "form-action 'none'",
    "frame-ancestors 'none'",
  ].join("; "),
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "cache-control": "no-store",
};

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
};

const distOf = async () => {
  if (options.dist !== undefined) return options.dist;
  const dist = await mkdtemp(join(tmpdir(), "admin-ui-stand-in-"));
  await build({
    root,
    logLevel: "warn",
    build: {
      outDir: dist,
      emptyOutDir: true,
    },
  });
  return dist;
};

const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const now = Date.now();

const flag = (
  key,
  kind,
  description,
  variants,
  config,
  version,
  ago,
  by = "owner@example.com",
) => ({
  key,
  kind,
  variants,
  config: {
    description,
    weights: config.weights,
    default: config.default,
    exposure: config.exposure ?? 100,
    status: config.status ?? "running",
    killed: config.killed ?? false,
    targeting: config.targeting ?? {},
  },
  version,
  updatedAt: version === 0 ? null : now - ago,
  updatedBy: version === 0 ? null : by,
});

const offOn = (on) => ({ weights: { off: on ? 0 : 1, on: on ? 1 : 0 }, default: "off" });

let flags = [
  flag(
    "cat-school",
    "flag",
    "Whether the cat school tab is offered.",
    ["off", "on"],
    offOn(false),
    0,
    0,
  ),
  flag(
    "hints",
    "experiment",
    "Gentle hints on Home against a holdout that never sees them.",
    ["show", "hold"],
    { weights: { show: 9, hold: 1 }, default: "show", targeting: { minAppVersion: "1.2" } },
    7,
    3 * DAY,
  ),
  flag(
    "home-layout",
    "flag",
    "How Home is laid out around the room (Labs > Home).",
    ["classic", "immersive"],
    { weights: { classic: 50, immersive: 50 }, default: "classic" },
    4,
    2 * HOUR,
  ),
  flag(
    "mischief",
    "flag",
    "Whether the cat knocks things over now and then.",
    ["off", "on"],
    {
      ...offOn(false),
      status: "draft",
    },
    1,
    12 * DAY,
  ),
  flag(
    "pair-puzzles",
    "experiment",
    "Shared puzzles for the two partners in the evening.",
    ["off", "on"],
    {
      weights: { off: 1, on: 1 },
      default: "off",
      exposure: 40,
      targeting: { pairedSince: "2026-11-20T09:00Z", ageBands: ["18+"] },
    },
    3,
    26 * HOUR,
    "teammate@example.com",
  ),
  flag(
    "payments",
    "flag",
    "Whether the coin shop takes real money.",
    ["off", "on"],
    {
      ...offOn(false),
      killed: true,
    },
    5,
    6 * DAY,
  ),
  flag(
    "pick-tonight",
    "flag",
    "Whether To watch offers Pick tonight, the swipe deck.",
    ["on", "off"],
    {
      weights: { on: 1, off: 0 },
      default: "on",
    },
    2,
    40 * DAY,
  ),
  flag(
    "plus",
    "flag",
    "Whether Ourio Plus, the pair's monthly parcel, is offered and sold.",
    ["off", "on"],
    {
      ...offOn(false),
      status: "stopped",
    },
    2,
    9 * DAY,
  ),
  flag(
    "room-lighting",
    "flag",
    "How the rooms are lit (Labs > Lighting).",
    ["amber-lantern", "daylight", "candle"],
    { weights: { "amber-lantern": 1, daylight: 0, candle: 0 }, default: "amber-lantern" },
    0,
    0,
  ),
  flag(
    "room-shell",
    "flag",
    "Whether the room's walls are drawn live or baked.",
    ["live", "baked"],
    {
      weights: { live: 1, baked: 0 },
      default: "live",
    },
    0,
    0,
  ),
  flag(
    "rooms",
    "experiment",
    "Which places the pair can visit: the room, the city, or both.",
    ["both", "room-only", "city-only"],
    { weights: { both: 1, "room-only": 1, "city-only": 1 }, default: "both", exposure: 80 },
    9,
    45 * 60_000,
  ),
  flag(
    "story",
    "experiment",
    "A short story arc in the first week.",
    ["off", "on"],
    {
      weights: { off: 1, on: 1 },
      default: "off",
      status: "draft",
    },
    1,
    4 * DAY,
  ),
  flag(
    "window-view",
    "flag",
    "What the room's window looks out on (Labs > Window view).",
    ["suburb-night", "city-day", "sea"],
    { weights: { "suburb-night": 1, "city-day": 0, sea: 0 }, default: "suburb-night" },
    3,
    18 * DAY,
  ),
];

const setFlags = (next) => {
  flags = next;
};

const historyOf = (key) => {
  const item = flags.find((candidate) => candidate.key === key);
  if (item === undefined || item.version === 0) return [];
  const before = { ...item.config, exposure: 50 };
  const older = {
    ...before,
    weights: Object.fromEntries(item.variants.map((v, i) => [v, i === 0 ? 1 : 0])),
  };
  return [
    {
      id: 3,
      key,
      at: item.updatedAt,
      by: item.updatedBy,
      action: "edit",
      before,
      after: item.config,
    },
    {
      id: 2,
      key,
      at: item.updatedAt - 2 * DAY,
      by: "owner@example.com",
      action: "start",
      before: { ...older, status: "draft" },
      after: older,
    },
    {
      id: 1,
      key,
      at: item.updatedAt - 5 * DAY,
      by: "owner@example.com",
      action: "edit",
      before: null,
      after: { ...older, status: "draft" },
    },
  ];
};

// Vite loads the TypeScript module and the workspace packages it imports, as the panel's build does.
const loader = await createViteServer({
  root,
  logLevel: "warn",
  appType: "custom",
  server: { middlewareMode: true, hmr: false },
});
const { makeAnalytics } = await loader.ssrLoadModule("/scripts/stand-in-analytics.ts");
const analytics = makeAnalytics({ empty: options.empty });
const { makeFlows } = await loader.ssrLoadModule("/scripts/stand-in-flows.ts");
const flowsHandler = await makeFlows();

/** The Web flows routes answer from the Worker's own handlers (stand-in-flows.ts). */
const answerFlows = async (request, response, url) => {
  if (!url.pathname.startsWith("/admin/api/flow")) return false;
  const body = request.method === "GET" ? undefined : JSON.stringify(await readBody(request));
  const answer = await flowsHandler(
    new Request(url, {
      method: request.method,
      body,
      headers: { "content-type": "application/json" },
    }),
  );
  response.writeHead(answer.status, { ...securityHeaders, "content-type": "application/json" });
  response.end(await answer.text());
  return true;
};

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const send = (response, status, type, body) => {
  response.writeHead(status, { ...securityHeaders, "content-type": type });
  response.end(body);
};
const json = (response, status, value) =>
  send(response, status, "application/json; charset=utf-8", JSON.stringify(value));

const readBody = async (request) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  return JSON.parse(Buffer.concat(chunks).toString("utf8"));
};

const api = async (request, response, url) => {
  await sleep(Number(options.slow));
  const stand = { json, readBody, options, flags: () => flags, setFlags, historyOf };
  if (await answerOperations(request, response, url, stand)) return;
  if (await answerShop(request, response, url, stand)) return;
  if (await answerFlows(request, response, url)) return;
  if (await answerRecords(request, response, url, stand)) return;
  if (url.pathname === "/admin/api/me") {
    return json(response, 200, { email: "owner@example.com", environment: options.stage });
  }
  if (url.pathname === "/admin/api/flags" && request.method === "GET") {
    if (options.fail) return json(response, 500, { message: "stand-in failure" });
    return json(response, 200, { items: options.empty ? [] : flags });
  }
  // Only a saved funnel's POST carries a body here; a flag's PUT is read further down.
  const readBodyOf = async () =>
    request.method === "POST" && url.pathname === "/admin/api/funnels"
      ? await readBody(request)
      : undefined;
  if (url.pathname !== "/admin/api/flags" && url.pathname.startsWith("/admin/api/")) {
    const isRead = request.method === "GET";
    if (options.fail && isRead && url.pathname !== "/admin/api/flag-history") {
      const known = analytics("GET", url, undefined);
      if (known !== null) return json(response, 500, { message: "stand-in failure" });
    }
    const answer = analytics(request.method ?? "GET", url, await readBodyOf());
    if (answer !== null) {
      if (answer.body === undefined) {
        response.writeHead(answer.status, securityHeaders);
        return response.end();
      }
      return json(response, answer.status, answer.body);
    }
  }
  if (url.pathname === "/admin/api/flag-history") {
    return json(response, 200, { changes: historyOf(url.searchParams.get("key")) });
  }
  const put = url.pathname.match(/^\/admin\/api\/flags\/([a-z0-9-]+)$/);
  if (put !== null && request.method === "PUT") {
    const { config, expectedVersion } = await readBody(request);
    const item = flags.find((candidate) => candidate.key === put[1]);
    if (item === undefined) return json(response, 404, {});
    if (options.conflict || expectedVersion !== item.version) {
      return json(response, 409, { current: item.version + 1 });
    }
    const saved = {
      ...item,
      config,
      version: item.version + 1,
      updatedAt: Date.now(),
      updatedBy: "owner@example.com",
    };
    flags = flags.map((candidate) => (candidate.key === item.key ? saved : candidate));
    return json(response, 200, saved);
  }
  return json(response, 404, {});
};

const dist = await distOf();

const fileAt = async (pathname) => {
  const relative = normalize(pathname.slice(base.length)).replace(/^(\.\.[/\\])+/, "");
  const candidate = join(dist, relative === "" ? "index.html" : relative);
  const found = await stat(candidate).catch(() => null);
  if (found?.isFile()) return candidate;
  if (pathname.startsWith(`${base}assets/`)) return null;
  return join(dist, "index.html");
};

createServer(async (request, response) => {
  const url = new URL(request.url ?? "/", "http://stand-in");
  if (url.pathname.startsWith("/admin/api/")) return api(request, response, url);
  if (url.pathname.startsWith("/v1/shop/art/")) return serveShopArt(response, url);
  const underBase = url.pathname.startsWith(base) || `${url.pathname}/` === base;
  if (!underBase) return send(response, 404, "text/plain", "not found");
  const file = await fileAt(url.pathname);
  if (file === null) return send(response, 404, "text/plain", "not found");
  send(response, 200, TYPES[extname(file)] ?? "application/octet-stream", await readFile(file));
}).listen(Number(options.port), () => {
  console.log(
    `stand-in on http://localhost:${options.port}${base} (stage ${options.stage}, ${dist})`,
  );
});
