// Every query of the panel against the Worker's own routes, not the stand-in: the Worker writes an
// absent field as `null` (`respondJson`), which the stand-in never does, so a Schema that refuses
// `null` passes against the stand-in and fails behind Access.
import { Clock, type Context, Effect, Exit, Layer, Schema } from "effect";
import { Digest } from "effect/crypto";
import { FetchHttpClient, HttpClient, HttpClientRequest, HttpRouter } from "effect/http";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { makeSeed } from "@billet/backend-admin/seed-data";
import { AdminData } from "@billet/backend-admin/admin-data";
import { AnalyticsEngineReader } from "@billet/backend-admin/analytics-engine-reader";
import { AppStatusStore } from "@billet/backend-admin/app-status-store";
import { FunnelStore } from "@billet/backend-admin/funnel-store";
import { AdminRoutes, CurrentAdmin, PanelEnvironment } from "@billet/backend-admin/admin-routes";
import { AdminReadRoutes } from "@billet/backend-admin/admin-read-api-live";
import { panelApiPrefix } from "@billet/contracts-admin-api/admin-read-api";
import { ReviewAdminRoutes } from "@billet/backend-admin/admin-review";
import { FlowsAdminRoutes } from "@billet/backend-admin/admin-flows";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { InMemoryFlowRunStore } from "@billet/backend-flows/test/in-memory-flow-run-store";
import { InMemoryFlowStore } from "@billet/backend-flows/test/in-memory-flow-store";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json" with { type: "json" };
import { makeInMemoryAppStatusStore } from "@billet/backend-admin/test/in-memory-app-status-store";
import { makeInMemoryFunnelStore } from "@billet/backend-admin/test/in-memory-funnel-store";
import { Experiments } from "@billet/backend-flags/experiments";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsRepository } from "@billet/backend-flags/flags-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { makeInMemoryFlagConfigRepository } from "@billet/backend-flags/test/in-memory-flag-config-repository";
import { makeInMemoryFlagsRepository } from "@billet/backend-flags/test/in-memory-flags-repository";
import { OnboardingCatalogue } from "@billet/backend-onboarding/catalogue";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { makeInMemoryPairingRepository } from "@billet/backend-pairing/test/in-memory-pairing-repository";
import { InMemoryShopArt } from "@billet/backend-shop/test/in-memory-shop-art";
import { InMemoryShopStore } from "@billet/backend-shop/test/in-memory-shop-store";
import { ReviewService } from "@billet/backend-review/review-service";
import { ReviewCode, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { ListAudit } from "../src/audit/audit-api.ts";
import { GetAppEvents } from "../src/events/events-api.ts";
import { ListExperiments } from "../src/experiments/experiments-api.ts";
import { GetFeatures } from "../src/features/features-api.ts";
import { FlagHistory, ListFlags } from "../src/flags/flags-api.ts";
import { GetFunnel, ListSavedFunnels } from "../src/funnels/funnels-api.ts";
import { GetStatus, StatusHistory } from "../src/maintenance/status-api.ts";
import { GetOnboarding } from "../src/onboarding/onboarding-api.ts";
import { GetOverview } from "../src/overview/overview-api.ts";
import { GetPair } from "../src/pairs/pairs-api.ts";
import { GetPurchases } from "../src/purchases/purchases-api.ts";
import { GetReports } from "../src/reports/reports-api.ts";
import { GetReview, postIssue, postReviewAction } from "../src/review/review-api.ts";
import {
  createShopItem,
  ListShopItems,
  putShopOrder,
  saveShopItem,
  ShopHistory,
} from "../src/shop/shop-api.ts";
import { GetRetention } from "../src/retention/retention-api.ts";
import { GetMe } from "../src/shell/me-api.ts";
import { GetTrends } from "../src/trends/trends-api.ts";
import {
  createFlow,
  GetFlow,
  GetFlowCounts,
  GetFlowHistory,
  ListFlows,
  publishFlow,
  rollbackFlow,
  saveDraft,
  setLive,
} from "../src/flows/flows-api.ts";

/** The panel's moment, so the seed's days fall inside every range the queries ask for. */
const now = Date.UTC(2026, 9, 31, 22, 42);
const today = "2026-10-31";
const fixedClock: Clock.Clock = {
  currentTimeMillis: Effect.succeed(now),
  currentTimeMillisUnsafe: () => now,
  currentTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  currentTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  monotonicTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  monotonicTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  sleep: () => Effect.void,
};
const origin = "https://admin.test";
const user = Schema.decodeSync(UserId);
const pair = Schema.decodeSync(PairId);
const flagKey = Schema.decodeSync(ExperimentKey);
const variant = Schema.decodeSync(VariantId);

/** One of every record row, each nullable column left empty, as D1 hands them over. */
const records = {
  purchases: {
    purchases: [
      {
        originalTransactionId: "2000001",
        transactionId: "2000001",
        ownerId: "pair-1",
        productId: "com.mikitahimpel.billet.coins.small",
        coins: 100,
        environment: "Production",
        status: "refunded",
        refunds: 1,
        flagged: true,
        purchasedAt: 1_000,
        createdAt: 1_000,
        updatedAt: 2_000,
      },
    ],
    ledger: [
      {
        id: "purchase:2000001",
        ownerId: "pair-1",
        kind: "purchase",
        amount: 100,
        productId: "com.mikitahimpel.billet.coins.small",
        at: 1_000,
      },
    ],
    notifications: [
      {
        notificationUuid: "n-1",
        type: "TEST",
        subtype: null,
        environment: null,
        originalTransactionId: null,
        outcome: "ignored",
        receivedAt: 3_000,
      },
    ],
  },
  reports: {
    reports: [
      {
        id: "r-1",
        reporterId: "u-a",
        reportedId: "u-b",
        pairId: "pair-1",
        reason: "spam",
        details: null,
        noteId: null,
        createdAt: 4_000,
      },
    ],
    total: 1,
  },
  onboarding: {
    rows: [{ stepId: "a-retired-step", kind: "Skipped", optionIds: [], value: null }],
    accounts: 1,
  },
};

const reviewCode = Schema.decodeSync(ReviewCode)("23456789ABCDEFGHJKLMNPQRST");

/** The review pair as the Worker lists it: never claimed, so every "last" is empty. */
const reviewService = (seeded: boolean) =>
  ReviewService.of({
    claim: () => Effect.succeed(pair("pair-review")),
    status: Effect.succeed({
      partner: null,
      pairId: null,
      codes: seeded
        ? [
            {
              lastFour: "QRST",
              createdAt: 1_000,
              createdBy: "owner@example.com",
              expiresAt: now + 1_000,
              revokedAt: null,
              claims: 0,
              lastClaimedAt: null,
              live: true,
            },
          ]
        : [],
      changes: seeded
        ? [{ id: 1, at: 1_000, by: "owner@example.com", action: "revoke", lastFour: null }]
        : [],
    }),
    issue: (_, days) =>
      Effect.succeed({ code: reviewCode, lastFour: "QRST", expiresAt: now + days * 86_400_000 }),
    revoke: () => Effect.void,
    wipe: () => Effect.void,
  });

/** A Worker with nothing saved and no events, or with the seed's pairs and one of every change. */
const makeWorker = (seeded: boolean) => {
  const seed = seeded ? makeSeed({ today, weeks: 4 }) : null;
  const configs = makeInMemoryFlagConfigRepository();
  const pairing = makeInMemoryPairingRepository();
  const appStatus = makeInMemoryAppStatusStore();
  const funnels = makeInMemoryFunnelStore();
  const flowRoutes = FlowsAdminRoutes.pipe(
    Layer.provide(
      Layer.mergeAll(
        FlowEditor.layer.pipe(
          Layer.provide(Layer.mergeAll(InMemoryFlowStore(), InMemoryFlowRunStore())),
        ),
        Layer.succeed(CurrentAdmin, { email: "owner@example.com" }),
      ),
    ),
  );
  const routes = Layer.mergeAll(
    AdminRoutes,
    AdminReadRoutes(panelApiPrefix),
    ReviewAdminRoutes,
    flowRoutes,
  ).pipe(
    Layer.provide(
      Layer.mergeAll(
        FlagsService.layer,
        Layer.succeed(CurrentAdmin, { email: "owner@example.com" }),
        Layer.succeed(PanelEnvironment, { name: "dev" }),
      ).pipe(
        Layer.provideMerge(
          Layer.mergeAll(
            Layer.succeed(PairingRepository, pairing.repository),
            InMemoryShopStore(),
            InMemoryShopArt(),
            Layer.succeed(FlagsRepository, makeInMemoryFlagsRepository().repository),
            Layer.succeed(FlagConfigRepository, configs.repository),
            Layer.succeed(AdminData, {
              events: Effect.succeed(seed?.events ?? []),
              details: Effect.succeed(seed?.details ?? []),
              installs: Effect.succeed([]),
              assignments: Effect.succeed(seed?.flags ?? []),
              userCount: Effect.succeed(seed?.users.length ?? 0),
              purchases: () =>
                Effect.succeed(
                  seeded ? records.purchases : { purchases: [], ledger: [], notifications: [] },
                ),
              economy: () => Effect.succeed({ days: [], pairDays: [] }),
              onboarding: Effect.succeed(seeded ? records.onboarding : { rows: [], accounts: 0 }),
              reports: () => Effect.succeed(seeded ? records.reports : { reports: [], total: 0 }),
              pair: () => Effect.succeed({ members: 2, pairedAt: seeded ? 1_000 : null }),
            }),
            Layer.succeed(FunnelStore, funnels.store),
            Layer.succeed(ReviewService, reviewService(seeded)),
            AnalyticsEngineReader.none,
            Layer.succeed(AppStatusStore, appStatus.store),
            Experiments.live,
            OnboardingCatalogue.seed,
            Digest.layerWebCrypto,
          ),
        ),
      ),
    ),
  );
  const web = HttpRouter.toWebHandler(routes, {
    disableLogger: true,
    middleware: (effect) => Effect.provideService(effect, Clock.Clock, fixedClock),
  });
  const fetchWorker = ((input: RequestInfo | URL, init?: RequestInit) =>
    web.handler(new Request(new URL(String(input), origin), init))) as typeof fetch;
  // The panel asks for paths, as a page does; outside a browser there is no origin to resolve
  // them against.
  const client = Layer.effect(
    HttpClient.HttpClient,
    Effect.map(HttpClient.HttpClient, HttpClient.mapRequest(HttpClientRequest.prependUrl(origin))),
  ).pipe(
    Layer.provide(FetchHttpClient.layer),
    Layer.provide(Layer.succeed(FetchHttpClient.Fetch, fetchWorker)),
  );
  const write = (path: string, method: string, body: unknown) =>
    fetchWorker(path, {
      method,
      body: JSON.stringify(body),
      headers: { "content-type": "application/json" },
    }).then((response) => expect(response.status).toBeLessThan(300));
  const prepare = async () => {
    if (!seeded) return;
    await Effect.runPromise(
      pairing.repository.saveInvite({
        codeHash: "h",
        ownerId: user("u-a"),
        createdAt: 1,
        expiresAt: 9,
      }),
    );
    await Effect.runPromise(
      pairing.repository.claimInvite({
        codeHash: "h",
        claimerId: user("u-b"),
        pairId: pair("pair-1"),
        now: 2,
      }),
    );
    await write("/admin/api/status", "PUT", {
      status: {
        maintenance: {
          active: true,
          message: { key: "maintenance.default", text: "Back soon." },
          until: "2026-12-01T10:00:00Z",
        },
        notice: { key: "notice.default", text: "New build." },
      },
      expectedVersion: 0,
    });
    await write("/admin/api/status", "PUT", {
      status: { maintenance: { active: false } },
      expectedVersion: 1,
    });
    await write("/admin/api/experiments/home-layout/start", "POST", { expectedVersion: 0 });
    await write("/admin/api/pairs/pair-1/overrides/home-layout", "PUT", { variant: "classic" });
    await write("/admin/api/funnels", "POST", {
      name: "Claimed to note",
      definition: { steps: ["PairClaimed", "NoteSent"], window: "7d", unit: "pair" },
    });
  };
  return { client, prepare, dispose: () => web.dispose() };
};

/** Runs the panel's own fetcher of a query, as the page would, against one Worker. */
const ask = (
  client: Layer.Layer<HttpClient.HttpClient>,
  query: Effect.Effect<unknown, unknown, HttpClient.HttpClient>,
) => Effect.runPromise(query.pipe(Effect.provide(client), Effect.exit));

const valueOf = (exit: Exit.Exit<unknown, unknown>) =>
  Exit.isSuccess(exit) ? exit.value : Promise.reject(new Error(JSON.stringify(exit.cause)));

const run = <S, A, E, R>(
  service: Context.Key<S, (args: A) => Effect.Effect<unknown, E>>,
  layer: Layer.Layer<S, never, R>,
  args: A,
) =>
  Effect.gen(function* () {
    const fetcher = yield* service;
    return yield* fetcher(args);
  }).pipe(Effect.provide(layer));

describe.each([
  ["nothing saved yet", false],
  ["the seed and one of every change", true],
])("the panel reads the Worker's answers: %s", (_, seeded) => {
  const worker = makeWorker(seeded);
  beforeAll(() => worker.prepare());
  afterAll(() => worker.dispose());

  const queries = {
    me: run(GetMe, GetMe.layer, {}),
    status: run(GetStatus, GetStatus.layer, {}),
    statusHistory: run(StatusHistory, StatusHistory.layer, { limit: 50 }),
    flags: run(ListFlags, ListFlags.layer, {}),
    flagHistory: run(FlagHistory, FlagHistory.layer, { key: flagKey("home-layout") }),
    audit: run(ListAudit, ListAudit.layer, {}),
    experiments: run(ListExperiments, ListExperiments.layer, {}),
    pair: run(GetPair, GetPair.layer, { pairId: pair("pair-1") }),
    overview: run(GetOverview, GetOverview.layer, { days: "30" }),
    appEvents: run(GetAppEvents, GetAppEvents.layer, { days: "30" }),
    retention: run(GetRetention, GetRetention.layer, {}),
    features: run(GetFeatures, GetFeatures.layer, { split: "home-layout" }),
    savedFunnels: run(ListSavedFunnels, ListSavedFunnels.layer, {}),
    funnel: run(GetFunnel, GetFunnel.layer, {
      steps: ["PairClaimed", "NoteSent"],
      window: "7d",
      unit: "pair",
      range: "90",
      split: "home-layout",
    }),
    trends: run(GetTrends, GetTrends.layer, {
      event: "AppOpened",
      metric: "count",
      interval: "day",
      range: "90",
      split: "variant",
      key: "home-layout",
    }),
    purchases: run(GetPurchases, GetPurchases.layer, {}),
    reports: run(GetReports, GetReports.layer, {}),
    onboarding: run(GetOnboarding, GetOnboarding.layer, {}),
    review: run(GetReview, GetReview.layer, {}),
    shopItems: run(ListShopItems, ListShopItems.layer, {}),
    shopHistory: run(ShopHistory, ShopHistory.layer, {}),
    flows: run(ListFlows, ListFlows.layer, {}),
  } as const;

  it.each(Object.keys(queries))("decodes %s", async (name) => {
    const exit = await ask(worker.client, queries[name as keyof typeof queries]);
    expect(exit._tag === "Success" ? "decoded" : JSON.stringify(exit.cause)).toBe("decoded");
  });

  it.skipIf(seeded)("reads a status that was never saved as version 0 with no author", async () => {
    const value = await valueOf(await ask(worker.client, queries.status));
    expect(value).toMatchObject({ version: 0, updatedAt: null, updatedBy: null });
  });

  it("reads App Review's answers to a new code, a revoke and a wipe", async () => {
    const actions = Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      return [
        yield* postIssue(client, 7),
        yield* postReviewAction(client, "revoke"),
        yield* postReviewAction(client, "wipe"),
      ];
    });
    const value = await valueOf(await ask(worker.client, actions));
    expect(value).toEqual([
      {
        _tag: "Issued",
        code: { code: reviewCode, lastFour: "QRST", expiresAt: now + 7 * 86_400_000 },
      },
      { _tag: "Done" },
      { _tag: "Done" },
    ]);
  });

  it("reads the Shop's answers to a create, an edit, a stale edit, a used id and a move", async () => {
    const lamp = Schema.decodeSync(ShopCatalogItem)({
      id: "test-lamp",
      kind: "furniture",
      name: "Test lamp",
      rarity: "common",
      price: 100,
      section: "furniture",
      sortOrder: 990,
      asset: { _tag: "Bundled", id: "test-lamp" },
    });
    const writes = Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      const created = yield* createShopItem(client, lamp, true);
      const version = created._tag === "Saved" ? created.saved.version : -1;
      return [
        created,
        yield* saveShopItem(client, { ...lamp, price: 120 }, false, version),
        yield* saveShopItem(client, { ...lamp, price: 140 }, false, version),
        yield* createShopItem(client, lamp, true),
        yield* putShopOrder(client, [lamp.id]),
      ];
    });
    const value = await valueOf(await ask(worker.client, writes));
    expect((value as ReadonlyArray<{ readonly _tag: string }>).map((o) => o._tag)).toEqual([
      "Saved",
      "Saved",
      "Conflict",
      "Exists",
      "Done",
    ]);
    const history = await valueOf(await ask(worker.client, queries.shopHistory));
    expect(history).toEqual(
      expect.arrayContaining([expect.objectContaining({ itemId: lamp.id, action: "create" })]),
    );
  });

  it("reads the Web flows answers to a create, saves, a used slug, publishes and a rollback", async () => {
    const slug = seeded ? "panel-quiz-seeded" : "panel-quiz";
    const definition = { ...couplesQuiz, slug };
    const flowQueries = Effect.gen(function* () {
      return [
        yield* run(GetFlow, GetFlow.layer, { slug }),
        yield* run(GetFlowCounts, GetFlowCounts.layer, { slug, days: "7" }),
        yield* run(GetFlowHistory, GetFlowHistory.layer, { slug }),
      ];
    });
    const writes = Effect.gen(function* () {
      const client = yield* HttpClient.HttpClient;
      const created = yield* createFlow(client, "Panel quiz", definition);
      const revision = created._tag === "Done" ? created.flow.revision : -1;
      const draft = { title: "Panel quiz", definition, expectedRevision: revision };
      const saved = yield* saveDraft(client, slug, draft);
      const stale = yield* saveDraft(client, slug, draft);
      const used = yield* createFlow(client, "Again", definition);
      const unfit = yield* saveDraft(client, slug, {
        ...draft,
        definition: { ...definition, theme: "neon" },
        expectedRevision: revision + 1,
      });
      const broken = yield* saveDraft(client, slug, {
        ...draft,
        definition: { ...definition, disclaimer: "Just for fun." },
        expectedRevision: revision + 1,
      });
      const refused = yield* publishFlow(client, slug, revision + 2);
      const fixed = yield* saveDraft(client, slug, { ...draft, expectedRevision: revision + 2 });
      const first = yield* publishFlow(client, slug, revision + 3);
      yield* saveDraft(client, slug, { ...draft, expectedRevision: revision + 4 });
      const second = yield* publishFlow(client, slug, revision + 5);
      const split = yield* setLive(
        client,
        slug,
        [
          { version: 1, weight: 50 },
          { version: 2, weight: 50 },
        ],
        revision + 6,
      );
      const back = yield* rollbackFlow(client, slug, 1, revision + 7);
      return [
        created,
        saved,
        stale,
        used,
        unfit,
        broken,
        refused,
        fixed,
        first,
        second,
        split,
        back,
      ];
    });
    const outcomes = (await valueOf(await ask(worker.client, writes))) as ReadonlyArray<{
      readonly _tag: string;
    }>;
    expect(outcomes.map((outcome) => outcome._tag)).toEqual([
      "Done",
      "Done",
      "Conflict",
      "Exists",
      "Refused",
      "Done",
      "Problems",
      "Done",
      "Done",
      "Done",
      "Done",
      "Done",
    ]);
    expect(outcomes[4]).toMatchObject({ message: expect.stringContaining("theme") });
    expect(outcomes[11]).toMatchObject({ flow: { live: [{ version: 1, weight: 100 }] } });
    const [detail, counts, history] = (await valueOf(
      await ask(worker.client, flowQueries),
    )) as ReadonlyArray<unknown>;
    expect(detail).toMatchObject({ flow: { slug, latest: 2, hasDraft: false } });
    expect(counts).toEqual({ days: 7, steps: [] });
    expect(history).toEqual(
      expect.arrayContaining([expect.objectContaining({ flow: slug, action: "rollback" })]),
    );
  });

  it("refuses more days than a code may live with the Worker's reason", async () => {
    const refused = Effect.flatMap(HttpClient.HttpClient, (client) => postIssue(client, 31));
    const value = await valueOf(await ask(worker.client, refused));
    expect(value).toMatchObject({ _tag: "Refused", message: expect.any(String) });
  });

  it.skipIf(!seeded)("names the override's variant", async () => {
    const value = await valueOf(await ask(worker.client, queries.pair));
    expect(value).toMatchObject({
      _tag: "Found",
      pair: { overrides: [{ key: "home-layout", variant: variant("classic") }] },
    });
  });
});
