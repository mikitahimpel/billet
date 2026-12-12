// Made-up answers for the Experiments, Audit log and other operations pages of the stand-in
// (stand-in.mjs). `answer` returns true when it sent a response, false to let the caller go on.
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const now = Date.now();

const interval = (share, of) => {
  if (of === 0) return null;
  const spread = 1.96 * Math.sqrt((share * (1 - share)) / of);
  return { low: Math.max(0, share - spread), high: Math.min(1, share + spread) };
};

const variant = (name, pairs, of, count, medianHours) => ({
  variant: name,
  pairs,
  northStar: {
    of,
    count,
    share: of === 0 ? null : count / of,
    interval: interval(of === 0 ? 0 : count / of, of),
  },
  medianToFirstNote: medianHours === null ? null : medianHours * HOUR,
});

const estimate = (value, spread) => ({ value, low: value - spread, high: value + spread });

const metric = (id, label, description, role, unit, variants, status = "ready") => ({
  id,
  label,
  description,
  role,
  unit,
  status,
  waitingFor: status === "waiting" ? "crash monitoring (#38)" : null,
  variants,
});

const measured = (name, pairs, value, spread, vs = null, change = null) => ({
  variant: name,
  pairs,
  estimate: pairs < 5 ? null : estimate(value, spread),
  vsBaseline: pairs < 5 ? null : vs,
  change: pairs < 5 ? null : change,
});

const metricsFor = (names, baseline, worse) => [
  metric(
    "d7BothActive",
    "D7 both active",
    "Both partners opened the app or sent a note on day 7",
    "secondary",
    "share",
    names.map((name, index) =>
      measured(
        name,
        40 - index * 6,
        0.42 + index * 0.03,
        0.08,
        name === baseline ? null : estimate(index * 0.03, 0.1),
        name === baseline ? null : "unclear",
      ),
    ),
  ),
  metric(
    "opensPerDay",
    "App opens per pair per day",
    "Opens by both partners on days 0 to 6, over 7",
    "guardrail",
    "perDay",
    names.map((name, index) =>
      measured(
        name,
        40 - index * 6,
        3.1 - (worse && name !== baseline ? 0.9 : 0),
        0.3,
        name === baseline ? null : estimate(worse ? -0.9 : 0.1, 0.4),
        name === baseline ? null : worse ? "worse" : "unclear",
      ),
    ),
  ),
  metric(
    "crashFree",
    "Crash-free share",
    "Pairs with no crash in their first week",
    "guardrail",
    "share",
    names.map((name) => measured(name, 0, 0, 0)),
    "waiting",
  ),
];

const RESULTS = {
  hints: {
    variants: [variant("show", 61, 48, 29, 5.5), variant("hold", 9, 7, 1, 30)],
    verdict: {
      kind: "ahead",
      leader: "show",
      small: false,
      text: "show looks better: its 95% interval doesn't overlap the others'.",
    },
    baseline: "show",
    worse: false,
  },
  "pair-puzzles": {
    variants: [variant("off", 14, 6, 2, 12), variant("on", 12, 4, 2, 9)],
    verdict: {
      kind: "overlap",
      leader: null,
      small: true,
      text: "Not enough data yet: the 95% intervals overlap and the smallest variant has 4 of the 10 pairs at day 7 worth reading.",
    },
    baseline: "off",
    worse: false,
  },
  rooms: {
    variants: [
      variant("both", 44, 38, 17, 7),
      variant("room-only", 41, 35, 14, 8.5),
      variant("city-only", 39, 31, 12, 11),
    ],
    verdict: {
      kind: "overlap",
      leader: null,
      small: false,
      text: "No difference yet: the 95% intervals overlap.",
    },
    baseline: "both",
    worse: true,
  },
};

const resultsOf = (item) => {
  const found = RESULTS[item.key];
  if (item.kind !== "experiment" || found === undefined) return null;
  const names = found.variants.map((v) => v.variant);
  const metrics = metricsFor(names, found.baseline, found.worse);
  return {
    variants: found.variants,
    caution: "",
    verdict: found.verdict,
    baseline: found.baseline,
    metrics,
    warnings: found.worse
      ? names
          .filter((name) => name !== found.baseline)
          .map((name) => ({
            metric: "opensPerDay",
            variant: name,
            text: `App opens per pair per day is worse for ${name}: −0.90 against ${found.baseline} (95% −1.30 to −0.50).`,
          }))
      : [],
  };
};

const TRANSITIONS = {
  start: (config) => ({ ...config, status: "running" }),
  stop: (config) => ({ ...config, status: "stopped" }),
  kill: (config) => ({ ...config, killed: true }),
  unkill: (config) => ({ ...config, killed: false }),
};

const overrideChanges = [
  {
    id: 900,
    key: "home-layout",
    at: now - 5 * HOUR,
    by: "owner@example.com",
    action: "override",
    pairId: "0f5e2a7c-3b1d-4e8a-9c6f-2d7b8a1e4c90",
    before: null,
    after: { variant: "immersive" },
  },
  {
    id: 901,
    key: "home-layout",
    at: now - 3 * DAY,
    by: "owner@example.com",
    action: "clear-override",
    pairId: "0f5e2a7c-3b1d-4e8a-9c6f-2d7b8a1e4c90",
    before: { variant: "classic" },
    after: null,
  },
];

let statusChanges = [
  {
    version: 3,
    at: now - 2 * DAY,
    by: "owner@example.com",
    status: {
      maintenance: { active: false },
      minVersion: "1.2",
      notice: { key: "notice.update", text: "A new build is out with the winter room." },
    },
  },
  {
    version: 2,
    at: now - 2 * DAY - 2 * HOUR,
    by: "owner@example.com",
    status: {
      maintenance: {
        active: true,
        message: { key: "maintenance.db", text: "We're moving the notes to a bigger shelf." },
        until: new Date(now - 2 * DAY).toISOString().replace(/\.\d{3}Z$/, "Z"),
      },
      minVersion: "1.2",
    },
  },
  {
    version: 1,
    at: now - 20 * DAY,
    by: "teammate@example.com",
    status: { maintenance: { active: false }, minVersion: "1.2" },
  },
];

const PAIR_ID = "0f5e2a7c-3b1d-4e8a-9c6f-2d7b8a1e4c90";

let overrides = [
  { key: "home-layout", variant: "immersive", setAt: now - 5 * HOUR, setBy: "owner@example.com" },
];

const pairOf = (flags) => ({
  pairId: PAIR_ID,
  pairHash: "a41f09c2d7e3b856",
  members: 2,
  pairedAt: now - 9 * DAY,
  assignments: [
    { key: "hints", variant: "show", assignedAt: now - 9 * DAY },
    { key: "rooms", variant: "room-only", assignedAt: now - 8 * DAY },
    { key: "retired-test", variant: "b", assignedAt: now - 60 * DAY },
  ],
  overrides,
  decisions: flags.map((item) => {
    const override = overrides.find((o) => o.key === item.key);
    if (item.config.killed) return { key: item.key, variant: null, reason: "killed" };
    if (override !== undefined)
      return { key: item.key, variant: override.variant, reason: "override" };
    if (item.config.status === "draft") return { key: item.key, variant: null, reason: "draft" };
    if (item.key === "hints") return { key: item.key, variant: "show", reason: "stored" };
    if (item.config.exposure < 50)
      return { key: item.key, variant: null, reason: "outside-exposure" };
    return { key: item.key, variant: item.config.default, reason: "entered" };
  }),
  events: [
    { name: "AppOpened", count: 64 },
    { name: "NoteSent", count: 23 },
    { name: "CatPetted", count: 41 },
    { name: "WidgetAdded", count: 2 },
    { name: "PairClaimed", count: 1 },
  ],
});

const statusVersion = () => statusChanges[0]?.version ?? 0;

export const answer = async (request, response, url, stand) => {
  const { json, readBody, options } = stand;
  const respond = (status, value) => {
    json(response, status, value);
    return true;
  };
  if (url.pathname === "/admin/api/experiments" && request.method === "GET") {
    if (options.fail) return respond(500, { message: "stand-in failure" });
    const items = options.empty
      ? []
      : stand.flags().map((item) => ({ ...item, results: resultsOf(item) }));
    return respond(200, { items });
  }
  const action = url.pathname.match(
    /^\/admin\/api\/experiments\/([a-z0-9-]+)\/(start|stop|kill|unkill)$/,
  );
  if (action !== null && request.method === "POST") {
    const { expectedVersion } = await readBody(request);
    const item = stand.flags().find((candidate) => candidate.key === action[1]);
    if (item === undefined) return respond(404, { error: "not-found" });
    if (options.conflict || expectedVersion !== item.version) {
      return respond(409, { error: "conflict", current: item.version + 1 });
    }
    const saved = {
      ...item,
      config: TRANSITIONS[action[2]](item.config),
      version: item.version + 1,
      updatedAt: Date.now(),
      updatedBy: "owner@example.com",
    };
    stand.setFlags(stand.flags().map((c) => (c.key === item.key ? saved : c)));
    return respond(200, saved);
  }
  if (url.pathname === "/admin/api/flag-history" && !url.searchParams.has("key")) {
    const changes = stand
      .flags()
      .flatMap((item, index) =>
        stand.historyOf(item.key).map((change) => ({ ...change, id: index * 10 + change.id })),
      )
      .concat(overrideChanges)
      .toSorted((a, b) => b.at - a.at);
    return respond(200, { changes: options.empty ? [] : changes });
  }
  if (url.pathname === "/admin/api/status" && request.method === "GET") {
    const latest = options.empty ? undefined : statusChanges[0];
    return respond(200, {
      status: latest?.status ?? { maintenance: { active: false } },
      version: latest?.version ?? 0,
      updatedAt: latest?.at ?? null,
      updatedBy: latest?.by ?? null,
    });
  }
  if (url.pathname === "/admin/api/status" && request.method === "PUT") {
    const { status, expectedVersion } = await readBody(request);
    if (expectedVersion !== statusVersion()) {
      return respond(409, { error: "conflict", current: statusVersion() });
    }
    if (options.conflict) return respond(409, { error: "conflict", current: statusVersion() + 1 });
    const saved = { version: statusVersion() + 1, at: Date.now(), by: "owner@example.com", status };
    statusChanges = [saved, ...statusChanges];
    return respond(200, {
      status,
      version: saved.version,
      updatedAt: saved.at,
      updatedBy: saved.by,
    });
  }
  const pair = url.pathname.match(/^\/admin\/api\/pairs\/([^/]+)$/);
  if (pair !== null && request.method === "GET") {
    if (decodeURIComponent(pair[1]) !== PAIR_ID) return respond(404, { error: "not-found" });
    return respond(200, pairOf(stand.flags()));
  }
  const override = url.pathname.match(/^\/admin\/api\/pairs\/([^/]+)\/overrides\/([a-z0-9-]+)$/);
  if (override !== null && (request.method === "PUT" || request.method === "DELETE")) {
    const key = override[2];
    const flag = stand.flags().find((item) => item.key === key);
    if (flag === undefined) return respond(404, { error: "not-found" });
    overrides = overrides.filter((o) => o.key !== key);
    if (request.method === "PUT") {
      const { variant } = await readBody(request);
      if (!flag.variants.includes(variant)) {
        return respond(400, { error: "invalid", message: `${key} has no variant ${variant}` });
      }
      overrides = [...overrides, { key, variant, setAt: Date.now(), setBy: "owner@example.com" }];
    }
    response.writeHead(204);
    response.end();
    return true;
  }
  if (url.pathname === "/admin/api/status-history") {
    const limit = Number(url.searchParams.get("limit") ?? "50");
    return respond(200, { changes: options.empty ? [] : statusChanges.slice(0, limit) });
  }
  return false;
};
