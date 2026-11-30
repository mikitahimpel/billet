// Made-up answers for the Purchases, Reports, App Review and Onboarding pages of the stand-in
// (stand-in.mjs). `answer` returns true when it sent a response, false to let the caller go on.
// --fail answers 500 to their reads, --empty sends no rows, and --fail-writes answers 503 to the
// App Review actions, so each failed state can be seen.
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const now = Date.now();

const PAIRS = ["pair-4f2a", "pair-9c1e", "pair-b7d0", "pair-31aa"];
const pack = (size) => `com.mikitahimpel.billet.coins.${size}`;

const purchase = (index, owner, size, coins, environment, status, flagged, ago) => ({
  originalTransactionId: `20000${index}83125466${index}`,
  transactionId: `20000${index}83125466${index}`,
  ownerId: owner,
  productId: pack(size),
  coins,
  environment,
  status,
  refunds: status === "refunded" ? 1 : 0,
  flagged,
  purchasedAt: now - ago,
  createdAt: now - ago,
  updatedAt: now - (status === "refunded" ? ago / 3 : ago),
});

const purchases = [
  purchase(1, PAIRS[0], "small", 100, "Production", "credited", false, 2 * HOUR),
  purchase(2, PAIRS[1], "large", 1200, "Production", "refunded", true, 3 * DAY),
  purchase(3, PAIRS[2], "medium", 500, "Production", "credited", false, 5 * DAY),
  purchase(4, "demo:REVIEW", "small", 100, "Sandbox", "credited", false, 6 * DAY),
  purchase(5, PAIRS[0], "medium", 500, "Sandbox", "refunded", false, 9 * DAY),
  purchase(6, PAIRS[3], "small", 100, "Xcode", "credited", false, 14 * DAY),
];

const ledger = purchases
  .flatMap((p) => {
    const credit = {
      id: `purchase:${p.originalTransactionId}`,
      ownerId: p.ownerId,
      kind: "purchase",
      amount: p.coins,
      productId: p.productId,
      at: p.purchasedAt,
    };
    if (p.status !== "refunded") return [credit];
    const taken = p.flagged ? Math.round(p.coins / 3) : p.coins;
    return [
      credit,
      {
        id: `refund:${p.originalTransactionId}`,
        ownerId: p.ownerId,
        kind: "refund",
        amount: -taken,
        productId: p.productId,
        at: p.updatedAt,
      },
    ];
  })
  .toSorted((a, b) => b.at - a.at);

const notification = (index, type, subtype, transaction, outcome, ago) => ({
  notificationUuid: `7d0c9a1e-0000-4000-8000-00000000000${index}`,
  type,
  subtype,
  environment: transaction === null ? null : "Production",
  originalTransactionId: transaction,
  outcome,
  receivedAt: now - ago,
});

const notifications = [
  notification(1, "REFUND", null, purchases[1].originalTransactionId, "refunded", 1 * DAY),
  notification(
    2,
    "CONSUMPTION_REQUEST",
    null,
    purchases[1].originalTransactionId,
    "ignored",
    2 * DAY,
  ),
  notification(3, "TEST", null, null, "ignored", 4 * DAY),
  notification(4, "REFUND", null, purchases[4].originalTransactionId, "refunded", 3 * DAY),
];

const reports = [
  {
    id: "rep-1",
    reporterId: "user-a1",
    reportedId: "user-b2",
    pairId: PAIRS[1],
    reason: "harassment",
    details: "Keeps sending mean notes after I asked to stop.",
    noteId: "note-77f1",
    createdAt: now - 3 * HOUR,
  },
  {
    id: "rep-2",
    reporterId: "user-c3",
    reportedId: "user-d4",
    pairId: PAIRS[2],
    reason: "inappropriate-photo",
    details: null,
    noteId: "note-1a0c",
    createdAt: now - 2 * DAY,
  },
  {
    id: "rep-3",
    reporterId: "user-e5",
    reportedId: "user-f6",
    pairId: PAIRS[3],
    reason: "spam",
    details: "Reply at reporter@example.com",
    noteId: null,
    createdAt: now - 12 * DAY,
  },
];

// The review pair's state, changed by the actions as the Worker would.
const SYMBOLS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const newCode = () =>
  Array.from({ length: 24 }, () => SYMBOLS[Math.floor(Math.random() * SYMBOLS.length)]).join("");

const review = {
  pairId: PAIRS[0],
  codes: [
    {
      lastFour: "Q7MZ",
      createdAt: now - 4 * DAY,
      createdBy: "owner@example.com",
      expiresAt: now + 3 * DAY,
      revokedAt: null,
      claims: 2,
      lastClaimedAt: now - 20 * HOUR,
    },
    {
      lastFour: "K2PA",
      createdAt: now - 40 * DAY,
      createdBy: "teammate@example.com",
      expiresAt: now - 33 * DAY,
      revokedAt: null,
      claims: 1,
      lastClaimedAt: now - 38 * DAY,
    },
  ],
  changes: [
    { id: 2, at: now - 4 * DAY, by: "owner@example.com", action: "issue", lastFour: "Q7MZ" },
    { id: 1, at: now - 40 * DAY, by: "teammate@example.com", action: "issue", lastFour: "K2PA" },
  ],
};

const isLive = (code) => code.revokedAt === null && code.expiresAt > Date.now();

const reviewStatus = (empty) =>
  empty
    ? { partner: null, pairId: null, codes: [], changes: [] }
    : {
        partner: "user-review-partner",
        pairId: review.pairId,
        codes: review.codes.map((code) => ({ ...code, live: isLive(code) })),
        changes: review.changes,
      };

const record = (action, lastFour) => {
  review.changes.unshift({
    id: review.changes.length + 1,
    at: Date.now(),
    by: "owner@example.com",
    action,
    lastFour,
  });
};

const revokeLive = () => {
  const at = Date.now();
  const live = review.codes.filter(isLive);
  for (const code of live) code.revokedAt = at;
  return live[0]?.lastFour ?? null;
};

const MAX_DAYS = 30;

const option = (id, label, count) => ({ id, label, count });

const onboarding = {
  version: "2026-11-20",
  accounts: 184,
  steps: [
    {
      id: "together-since",
      kind: "Range",
      title: "How long have you been together?",
      native: false,
      answered: 150,
      skipped: 22,
      skipRate: 22 / 172,
      options: [],
      values: [
        { value: 1, count: 31 },
        { value: 2, count: 44 },
        { value: 3, count: 38 },
        { value: 5, count: 37 },
      ],
    },
    {
      id: "distance",
      kind: "Single",
      title: "Do you live together?",
      native: false,
      answered: 160,
      skipped: 8,
      skipRate: 8 / 168,
      options: [
        option("together", "We live together", 71),
        option("near", "Same city", 52),
        option("far", "Long distance", 37),
      ],
      values: [],
    },
    {
      id: "wishes",
      kind: "Multi",
      title: "What would you like more of?",
      native: false,
      answered: 120,
      skipped: 40,
      skipRate: 40 / 160,
      options: [
        option("notes", "Little notes", 88),
        option("games", "Games together", 54),
        option("plans", "Plans for the week", 31),
        option("photos", "Photos", 0),
      ],
      values: [],
    },
    {
      id: "nickname",
      kind: "Text",
      title: "What do you call your partner?",
      native: false,
      answered: 97,
      skipped: 61,
      skipRate: 61 / 158,
      options: [],
      values: [],
    },
    {
      id: "coat",
      kind: "OpenChoice",
      title: "Pick your cat",
      native: true,
      answered: 176,
      skipped: 0,
      skipRate: 0,
      options: [
        option("ginger", "ginger", 64),
        option("tuxedo", "tuxedo", 58),
        option("grey", "grey", 54),
      ],
      values: [],
    },
    {
      id: "invite",
      kind: "Single",
      title: "Invite your partner",
      native: true,
      answered: 0,
      skipped: 0,
      skipRate: null,
      options: [option("sent", "Sent", 0), option("later", "Later", 0)],
      values: [],
    },
  ],
  retired: [
    { stepId: "love-language", count: 41 },
    { stepId: "first-date", count: 12 },
  ],
};

const READS = new Set([
  "/admin/api/purchases",
  "/admin/api/reports",
  "/admin/api/review",
  "/admin/api/onboarding",
]);

export const answer = async (request, response, url, stand) => {
  const { json, readBody, options } = stand;
  const respond = (status, value) => {
    json(response, status, value);
    return true;
  };
  const noContent = () => {
    response.writeHead(204);
    response.end();
    return true;
  };
  const path = url.pathname;
  if (request.method === "GET" && READS.has(path) && options.fail) {
    return respond(500, { message: "stand-in failure" });
  }
  if (request.method === "GET" && path === "/admin/api/purchases") {
    return respond(
      200,
      options.empty
        ? { purchases: [], ledger: [], notifications: [] }
        : { purchases, ledger, notifications },
    );
  }
  if (request.method === "GET" && path === "/admin/api/reports") {
    return respond(
      200,
      options.empty ? { reports: [], total: 0 } : { reports, total: reports.length + 9 },
    );
  }
  if (request.method === "GET" && path === "/admin/api/onboarding") {
    return respond(
      200,
      options.empty
        ? {
            ...onboarding,
            accounts: 0,
            steps: onboarding.steps.map((step) => ({
              ...step,
              answered: 0,
              skipped: 0,
              skipRate: null,
              options: step.options.map((o) => ({ ...o, count: 0 })),
              values: [],
            })),
            retired: [],
          }
        : onboarding,
    );
  }
  if (request.method === "GET" && path === "/admin/api/review") {
    return respond(200, reviewStatus(options.empty));
  }
  if (request.method !== "POST" || !path.startsWith("/admin/api/review/")) return false;
  if (options["fail-writes"]) return respond(503, { error: "unavailable" });
  if (path === "/admin/api/review/code") {
    const { days } = await readBody(request);
    if (!Number.isInteger(days) || days < 1 || days > MAX_DAYS) {
      return respond(400, {
        error: "invalid",
        message: "The request is not in the expected shape.",
      });
    }
    revokeLive();
    const code = newCode();
    const issued = {
      lastFour: code.slice(-4),
      createdAt: Date.now(),
      createdBy: "owner@example.com",
      expiresAt: Date.now() + days * DAY,
      revokedAt: null,
      claims: 0,
      lastClaimedAt: null,
    };
    review.codes.unshift(issued);
    record("issue", issued.lastFour);
    return respond(201, { code, lastFour: issued.lastFour, expiresAt: issued.expiresAt });
  }
  if (path === "/admin/api/review/revoke") {
    record("revoke", revokeLive());
    return noContent();
  }
  if (path === "/admin/api/review/wipe") {
    review.pairId = null;
    record("wipe", null);
    return noContent();
  }
  return false;
};
