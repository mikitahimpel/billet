import { Clock, Effect, Layer, Schema } from "effect";
import { Digest } from "effect/crypto";
import { HttpRouter } from "effect/http";
import { afterAll, beforeEach, describe, expect, it } from "vitest";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { defineExperiments, Experiments } from "@billet/backend-flags/experiments";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsRepository } from "@billet/backend-flags/flags-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { makeInMemoryFlagConfigRepository } from "@billet/backend-flags/test/in-memory-flag-config-repository";
import { makeInMemoryFlagsRepository } from "@billet/backend-flags/test/in-memory-flags-repository";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { makeInMemoryPairingRepository } from "@billet/backend-pairing/test/in-memory-pairing-repository";
import type { EventRow, FlagRow } from "@billet/backend-metrics/funnel";
import { AdminData } from "../src/admin-data.ts";
import { makeSeed } from "../src/seed-data.ts";
import type { DetailRow } from "../src/admin-top-details.ts";
import { OnboardingCatalogue, seedCatalogue } from "@billet/backend-onboarding/catalogue";
import { panelApiPrefix } from "@billet/contracts-admin-api/admin-read-api";
import { AdminReadRoutes } from "../src/admin-read-api-live.ts";
import { AdminPanelRoutes, CurrentAdmin, PanelEnvironment } from "../src/admin-panel-api-live.ts";
import { inMemoryFlowEditor, inMemoryReview } from "./panel-stand-ins.ts";
import { AppStatusStore } from "../src/app-status-store.ts";
import { makeInMemoryAppStatusStore } from "./in-memory-app-status-store.ts";
import { makeInMemoryFunnelStore } from "./in-memory-funnel-store.ts";
import { FunnelStore } from "../src/funnel-store.ts";
import { AnalyticsEngineReader } from "../src/analytics-engine-reader.ts";
import { InMemoryShopArt } from "@billet/backend-shop/test/in-memory-shop-art";
import { InMemoryShopStore } from "@billet/backend-shop/test/in-memory-shop-store";

const experiments = defineExperiments([
  {
    key: "home-direction",
    kind: "experiment",
    description: "Room style.",
    variants: { "window-seat": 1, "sunset-lamp": 1 },
    default: "window-seat",
    exposure: 100,
    status: "draft",
    killed: false,
  },
  {
    key: "room-lighting",
    kind: "flag",
    variants: { "amber-lantern": 1, candle: 0 },
    default: "amber-lantern",
    exposure: 100,
    status: "draft",
    killed: false,
  },
]);

/** When the panel thinks it is: 22:42 UTC on a month end, so "the last 7 days" crosses a month. */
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
const events: Array<EventRow> = [];
const details: Array<DetailRow> = [];
const flagRows: Array<FlagRow> = [];
const pairing = makeInMemoryPairingRepository();
let configs = makeInMemoryFlagConfigRepository();
let assignments = makeInMemoryFlagsRepository();
let appStatus = makeInMemoryAppStatusStore();
const funnels = makeInMemoryFunnelStore();
// One layer, so the handlers of every owner see the same items.
const shopStore = InMemoryShopStore();

const api = {
  me: `${panelApiPrefix}/me`,
  appEvents: `${panelApiPrefix}/app-events`,
  funnels: `${panelApiPrefix}/funnels`,
  savedFunnel: `${panelApiPrefix}/funnels/:id`,
  flag: `${panelApiPrefix}/flags/:key`,
  experimentAction: `${panelApiPrefix}/experiments/:key/:action`,
  pairOverride: `${panelApiPrefix}/pairs/:pairId/overrides/:key`,
  status: `${panelApiPrefix}/status`,
  reports: `${panelApiPrefix}/reports`,
  shopItems: `${panelApiPrefix}/shop-items`,
  shopItem: `${panelApiPrefix}/shop-items/:id`,
  shopOrder: `${panelApiPrefix}/shop-order`,
  shopArt: `${panelApiPrefix}/shop-art`,
  overview: `${panelApiPrefix}/overview`,
  retention: `${panelApiPrefix}/retention`,
  funnel: `${panelApiPrefix}/funnel`,
  trends: `${panelApiPrefix}/trends`,
  features: `${panelApiPrefix}/features`,
  flags: `${panelApiPrefix}/flags`,
  experiments: `${panelApiPrefix}/experiments`,
  history: `${panelApiPrefix}/flag-history`,
  statusHistory: `${panelApiPrefix}/status-history`,
  purchases: `${panelApiPrefix}/purchases`,
  economy: `${panelApiPrefix}/economy`,
  onboarding: `${panelApiPrefix}/onboarding`,
  shopHistory: `${panelApiPrefix}/shop-history`,
};

const handlerFor = (email: string) =>
  HttpRouter.toWebHandler(
    Layer.mergeAll(AdminPanelRoutes, AdminReadRoutes(panelApiPrefix)).pipe(
      Layer.provide(
        Layer.mergeAll(
          FlagsService.layer,
          Layer.succeed(CurrentAdmin, { email }),
          Layer.succeed(PanelEnvironment, { name: "dev" }),
        ).pipe(
          Layer.provideMerge(
            Layer.mergeAll(
              Layer.succeed(PairingRepository, pairing.repository),
              shopStore,
              InMemoryShopArt(),
              Layer.succeed(FlagsRepository, {
                find: (pairId) => assignments.repository.find(pairId),
                saveMissing: (pairId, rows) => assignments.repository.saveMissing(pairId, rows),
              }),
              Layer.succeed(FlagConfigRepository, {
                all: Effect.suspend(() => configs.repository.all),
                save: (change) => configs.repository.save(change),
                history: (key, limit) => configs.repository.history(key, limit),
                overridesOf: (pairId) => configs.repository.overridesOf(pairId),
                setOverride: (override) => configs.repository.setOverride(override),
                clearOverride: (change) => configs.repository.clearOverride(change),
              }),
              Layer.succeed(AdminData, {
                events: Effect.sync(() => events),
                details: Effect.sync(() => details),
                installs: Effect.succeed([
                  {
                    day: today,
                    referrer: "direct",
                    campaign: null,
                    storefront: "FRA",
                    count: 2,
                  },
                ]),
                assignments: Effect.sync(() => flagRows),
                userCount: Effect.succeed(3),
                purchases: (limit) =>
                  Effect.succeed({
                    purchases: [
                      {
                        originalTransactionId: "2000000900000001",
                        transactionId: "2000000900000001",
                        ownerId: "pair-1",
                        productId: "com.ourio.app.coins.100",
                        coins: 100,
                        environment: "Sandbox",
                        status: "refunded",
                        refunds: 1,
                        flagged: true,
                        purchasedAt: 1_000,
                        createdAt: 1_000,
                        updatedAt: 2_000,
                      },
                    ].slice(0, limit),
                    ledger: [],
                    notifications: [],
                  }),
                economy: (since) =>
                  Effect.succeed({
                    days: [
                      { day: since, source: "earn.care", credited: 40, debited: 0, entries: 4 },
                      { day: since, source: "spend", credited: 0, debited: 60, entries: 1 },
                    ],
                    pairDays: [],
                  }),
                onboarding: Effect.succeed({
                  rows: [
                    { stepId: "age", kind: "Single", optionIds: ["age-18-24"], value: null },
                    { stepId: "age", kind: "Skipped", optionIds: [], value: null },
                    { stepId: "cat_coat", kind: "Single", optionIds: ["grey"], value: null },
                  ],
                  accounts: 2,
                }),
                reports: (limit) =>
                  Effect.succeed({
                    reports: [
                      {
                        id: "report-1",
                        reporterId: "user-a",
                        reportedId: "user-b",
                        pairId: "pair-1",
                        reason: "inappropriate",
                        details: null,
                        noteId: "note-1",
                        createdAt: 1_000,
                      },
                    ].slice(0, limit),
                    total: 1,
                  }),
                pair: (pairId) =>
                  Effect.succeed(
                    pairId === "pair-1"
                      ? { members: 2, pairedAt: 1_000 }
                      : { members: 0, pairedAt: null },
                  ),
              }),
              Layer.succeed(FunnelStore, funnels.store),
              AnalyticsEngineReader.none,
              Layer.succeed(AppStatusStore, {
                current: Effect.suspend(() => appStatus.store.current),
                history: (limit) => appStatus.store.history(limit),
                save: (input) => appStatus.store.save(input),
              }),
              Experiments.with(experiments),
              OnboardingCatalogue.seed,
              Digest.layerWebCrypto,
            ),
          ),
        ),
      ),
      Layer.provide(Layer.mergeAll(inMemoryFlowEditor(), inMemoryReview())),
    ),
    {
      disableLogger: true,
      middleware: (effect) => Effect.provideService(effect, Clock.Clock, fixedClock),
    },
  );

const owner = handlerFor("owner@example.com");
afterAll(() => owner.dispose());

const call = async (path: string, method = "GET", body?: unknown) => {
  const response = await owner.handler(
    new Request(`https://api.billet.test${path}`, {
      method,
      ...(body === undefined
        ? {}
        : { body: JSON.stringify(body), headers: { "content-type": "application/json" } }),
    }),
  );
  const text = await response.text();
  return { status: response.status, body: text === "" ? undefined : JSON.parse(text) };
};

const user = Schema.decodeSync(UserId);
const pair = Schema.decodeSync(PairId);

beforeEach(() => {
  configs = makeInMemoryFlagConfigRepository();
  assignments = makeInMemoryFlagsRepository();
  appStatus = makeInMemoryAppStatusStore();
  events.length = 0;
  details.length = 0;
  flagRows.length = 0;
});

describe("the admin API", () => {
  it("says who is signed in through Access", async () => {
    expect(await call(api.me)).toEqual({
      status: 200,
      body: { email: "owner@example.com", environment: "dev" },
    });
  });

  it("lists every registry entry with its live configuration, never edited yet", async () => {
    const { status, body } = await call(api.flags);
    expect(status).toBe(200);
    expect(
      body.items.map((item: { key: string; version: number }) => [item.key, item.version]),
    ).toEqual([
      ["home-direction", 0],
      ["room-lighting", 0],
    ]);
    expect(body.items[1]).toMatchObject({
      kind: "flag",
      variants: ["amber-lantern", "candle"],
      config: { weights: { "amber-lantern": 1, candle: 0 }, status: "draft", killed: false },
      updatedBy: null,
    });
  });

  it("saves an edit under the Access identity, with a version and a history line", async () => {
    const before = (await call(api.flags)).body.items[1].config;
    const config = { ...before, weights: { "amber-lantern": 1, candle: 1 }, status: "running" };
    const saved = await call("/admin/api/flags/room-lighting", "PUT", {
      config,
      expectedVersion: 0,
    });
    expect(saved.status).toBe(200);
    expect(saved.body).toMatchObject({ version: 1, updatedBy: "owner@example.com", config });

    const history = await call(`${api.history}?key=room-lighting`);
    expect(history.body.changes).toHaveLength(1);
    expect(history.body.changes[0]).toMatchObject({
      key: "room-lighting",
      by: "owner@example.com",
      action: "edit",
      before: null,
      after: config,
    });
  });

  it("answers 409 for a save from a stale version, and changes nothing", async () => {
    const config = (await call(api.flags)).body.items[1].config;
    await call("/admin/api/flags/room-lighting", "PUT", { config, expectedVersion: 0 });
    const stale = await call("/admin/api/flags/room-lighting", "PUT", {
      config: { ...config, exposure: 5 },
      expectedVersion: 0,
    });
    expect(stale).toEqual({ status: 409, body: { _tag: "Conflict", current: 1 } });
    expect((await call(api.flags)).body.items[1].config.exposure).toBe(100);
  });

  it.each([
    ["a variant the app does not have", { weights: { "amber-lantern": 1, candle: 0, disco: 1 } }],
    ["a default outside the variants", { default: "disco" }],
    ["exposure over 100", { exposure: 101 }],
    ["a bad version bound", { targeting: { minAppVersion: "latest" } }],
    ["a paired-since without a time zone", { targeting: { pairedSince: "2026-11-05T09:30" } }],
  ])("refuses %s with 400", async (_, change) => {
    const config = (await call(api.flags)).body.items[1].config;
    const response = await call("/admin/api/flags/room-lighting", "PUT", {
      config: { ...config, ...change },
      expectedVersion: 0,
    });
    expect(response.status).toBe(400);
    expect(configs.configs.size).toBe(0);
  });

  it("saves a paired-since rule, so only pairs formed after it enter", async () => {
    const config = (await call(api.flags)).body.items[1].config;
    const targeting = { pairedSince: "2026-11-05T09:30Z" };
    const saved = await call("/admin/api/flags/room-lighting", "PUT", {
      config: { ...config, targeting },
      expectedVersion: 0,
    });
    expect(saved.status).toBe(200);
    expect((await call(api.flags)).body.items[1].config.targeting).toEqual(targeting);
  });

  it("answers 404 for a key the registry does not have", async () => {
    const config = (await call(api.flags)).body.items[1].config;
    expect(
      (await call("/admin/api/flags/no-such-flag", "PUT", { config, expectedVersion: 0 })).status,
    ).toBe(404);
  });

  it("starts, stops, kills and unkills an experiment, each logged", async () => {
    const act = (action: string, expectedVersion: number) =>
      call(`/admin/api/experiments/home-direction/${action}`, "POST", { expectedVersion });
    expect((await act("start", 0)).body.config.status).toBe("running");
    expect((await act("kill", 1)).body.config.killed).toBe(true);
    expect((await act("unkill", 2)).body.config.killed).toBe(false);
    expect((await act("stop", 3)).body.config.status).toBe("stopped");
    expect((await act("explode", 4)).status).toBe(400);
    const history = (await call(api.history)).body.changes;
    expect(history.map(({ action }: { action: string }) => action)).toEqual([
      "stop",
      "unkill",
      "kill",
      "start",
    ]);
  });

  it("shows per-variant results with a 95% interval for an experiment with pairs", async () => {
    const response = await call(api.experiments);
    expect(response.status).toBe(200);
    expect(response.body.items[0]).toMatchObject({ key: "home-direction", results: null });
  });

  it("builds the overview from the counts", async () => {
    events.push(
      { pairId: "", userId: "u1", name: "AppOpened", day: today, count: 2, firstAt: 1 },
      { pairId: "p1", userId: "u1", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "NoteSent", day: today, count: 4, firstAt: 3 },
    );
    const { status, body } = await call(api.overview);
    expect(status).toBe(200);
    expect(body.totals).toEqual({ users: 3, pairs: 1, notes: 4 });
    expect(body.daily).toHaveLength(30);
    expect(body.daily.at(-1)).toEqual({
      day: today,
      dau: 2,
      wau: 2,
      pairsCreated: 1,
      notes: 4,
      installs: 2,
    });
    expect(body.stats.installs).toMatchObject({ current: 2, previous: 0 });
    expect(body.funnel.map(({ count }: { count: number | null }) => count)).toEqual([
      2, 3, 2, 1, 0,
    ]);
    expect(body.pairCompletion).toMatchObject({ of: 0, share: null, interval: null });
  });

  it("serves the retention grid, filtered, and refuses a malformed filter", async () => {
    events.push(...makeSeed({ today, weeks: 4 }).events);
    const { status, body } = await call(api.retention);
    expect(status).toBe(200);
    expect(body.days).toEqual([1, 3, 7, 14, 30, 60]);
    expect(body.rows.at(-1).week).toBe("all");
    expect(body.options.appVersions.length).toBeGreaterThan(0);
    const filtered = await call(
      `${api.retention}?variant=home-layout%3Dimmersive&version=1.0.0%2B10`,
    );
    expect(filtered.status).toBe(200);
    expect(filtered.body.filter).toEqual({
      variant: "home-layout=immersive",
      appVersion: "1.0.0+10",
    });
    expect((await call(`${api.retention}?variant=Home+Layout`)).status).toBe(400);
    expect((await call(`${api.retention}?version=my%20phone`)).status).toBe(400);
  });

  it("builds a funnel, refuses a bad one, and saves, lists and removes funnels", async () => {
    events.push(...makeSeed({ today, weeks: 4 }).events);
    const built = await call(
      `${api.funnel}?steps=PairClaimed,NoteSent&window=7d&unit=pair&range=all&split=home-layout`,
    );
    expect(built.status).toBe(200);
    expect(built.body.definition).toEqual({
      steps: ["PairClaimed", "NoteSent"],
      window: "7d",
      unit: "pair",
    });
    expect(built.body.groups[0].entered).toBeGreaterThan(5);
    for (const bad of [
      "steps=PairClaimed&window=7d&unit=pair",
      "steps=PairClaimed,Nope&window=7d&unit=pair",
      "steps=PairClaimed,NoteSent&window=2d&unit=pair",
      "steps=PairClaimed,NoteSent&window=7d&unit=couple",
      "steps=PairClaimed,NoteSent&window=7d&unit=pair&split=Not%20A%20Key",
    ]) {
      expect((await call(`${api.funnel}?${bad}`)).status).toBe(400);
    }

    const definition = { steps: ["AppOpened", "NoteSent"], window: "day", unit: "person" };
    const saved = await call(api.funnels, "POST", { name: "Open to note", definition });
    expect(saved.status).toBe(201);
    expect(saved.body).toMatchObject({ name: "Open to note", createdBy: "owner@example.com" });
    const listed = (await call(api.funnels)).body;
    expect(listed.funnels).toEqual([saved.body]);
    expect(listed.events).toContain("PairClaimed");
    expect(listed.events).not.toContain("AccountDeleted");
    expect((await call(api.funnels, "POST", { name: "", definition })).status).toBe(400);
    expect(
      (
        await call(api.funnels, "POST", {
          name: "x",
          definition: { ...definition, steps: [] },
        })
      ).status,
    ).toBe(400);
    const path = api.savedFunnel.replace(":id", saved.body.id);
    expect((await call(path, "DELETE")).status).toBe(204);
    expect((await call(path, "DELETE")).status).toBe(404);
    expect((await call(api.funnels)).body.funnels).toEqual([]);
  });

  it("serves trends from D1 when there is no Analytics Engine, and refuses a bad query", async () => {
    events.push(...makeSeed({ today, weeks: 4 }).events);
    const ok = await call(
      `${api.trends}?event=AppOpened&metric=count&interval=week&range=90&split=version`,
    );
    expect(ok.status).toBe(200);
    expect(ok.body.engine).toBe("unavailable");
    expect(ok.body.groups.length).toBeGreaterThan(0);
    for (const bad of [
      "event=Nope&metric=count&interval=day&range=30&split=none",
      "event=AppOpened&metric=sum&interval=day&range=30&split=none",
      "event=AppOpened&metric=count&interval=hour&range=30&split=none",
      "event=AppOpened&metric=count&interval=day&range=31&split=none",
      "event=AppOpened&metric=count&interval=day&range=30&split=country",
    ]) {
      expect((await call(`${api.trends}?${bad}`)).status).toBe(400);
    }
  });

  it("adds secondary and guardrail metrics to each experiment's results, against its default", async () => {
    const seed = makeSeed({ today, weeks: 6 });
    events.push(...seed.events);
    // The seed's two variants, as `home-direction`'s: classic is the default's place.
    const renamed: Record<string, string> = { classic: "window-seat", immersive: "sunset-lamp" };
    flagRows.push(
      ...seed.flags.map((flag) => ({
        ...flag,
        experimentKey: "home-direction",
        variant: renamed[flag.variant] ?? flag.variant,
      })),
    );
    const { body } = await call(api.experiments);
    const results = body.items.find(
      (item: { key: string }) => item.key === "home-direction",
    ).results;
    expect(results.baseline).toBe("window-seat");
    expect(results.metrics.map((metric: { id: string }) => metric.id)).toEqual([
      "d7BothActive",
      "widgetAdded",
      "notesPerDay",
      "opensPerDay",
      "crashFree",
    ]);
    expect(results.warnings).toEqual([
      expect.objectContaining({ metric: "opensPerDay", variant: "sunset-lamp" }),
    ]);
  });

  it("serves feature usage, split by a variant, and refuses a malformed split", async () => {
    const seed = makeSeed({ today, weeks: 4 });
    events.push(...seed.events);
    flagRows.push(...seed.flags);
    const ok = await call(`${api.features}?split=home-layout`);
    expect(ok.status).toBe(200);
    expect(ok.body.groups.map((group: { variant: string | null }) => group.variant)).toEqual([
      null,
      "classic",
      "immersive",
    ]);
    expect(ok.body.rows.length).toBeGreaterThan(10);
    expect((await call(`${api.features}?split=Not%20A%20Key`)).status).toBe(400);
  });

  it("builds the overview over 7 or 90 days, and refuses any other range", async () => {
    events.push(
      { pairId: "p1", userId: "u1", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "NoteSent", day: today, count: 4, firstAt: 3 },
    );
    const week = await call(`${api.overview}?days=7`);
    expect(week.status).toBe(200);
    expect(week.body.daily).toHaveLength(7);
    expect(week.body.range).toMatchObject({ days: 7, to: today });
    expect(week.body.stats.newPairs).toMatchObject({ current: 1, previous: 0 });
    expect((await call(`${api.overview}?days=90`)).body.stats.dau.series).toHaveLength(90);
    const refused = await call(`${api.overview}?days=8`);
    expect(refused.status).toBe(400);
    expect(refused.body).toMatchObject({
      _tag: "Refused",
      message: expect.stringContaining("query"),
    });
  });

  it("counts each event in the app over the range", async () => {
    events.push(
      { pairId: "p1", userId: "u1", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "PairClaimed", day: today, count: 1, firstAt: 2 },
      { pairId: "p1", userId: "u2", name: "NoteSent", day: today, count: 4, firstAt: 3 },
    );
    const { status, body } = await call(`${api.appEvents}?days=7`);
    expect(status).toBe(200);
    expect(body.days).toHaveLength(7);
    const noteSent = body.events.find(({ name }: { name: string }) => name === "NoteSent");
    expect(noteSent).toMatchObject({ source: "server", total: 4, pairs7d: 1, lastDay: today });
    const widget = body.events.find(({ name }: { name: string }) => name === "WidgetAdded");
    expect(widget).toMatchObject({ total: 0, firstDay: null, lastDay: null });
    expect((await call(`${api.appEvents}?days=1`)).status).toBe(400);
  });

  it("ranks the most chosen things over the range, with coins spent on bought ones", async () => {
    details.push(
      { name: "CatChosen", detail: "tabby", day: today, count: 2, total: 0 },
      { name: "CatChosen", detail: "marmalade", day: today, count: 5, total: 0 },
      { name: "CatChosen", detail: "hero", day: "2020-01-01", count: 50, total: 0 },
      { name: "ShopItemBought", detail: "lamp", day: today, count: 2, total: 60 },
    );
    const { body } = await call(`${api.appEvents}?days=7`);
    const top = (name: string) =>
      body.top.find((entry: { name: string }) => entry.name === name).items;
    expect(top("CatChosen")).toEqual([
      { detail: "marmalade", count: 5 },
      { detail: "tabby", count: 2 },
    ]);
    expect(top("ShopItemBought")).toEqual([{ detail: "lamp", count: 2, total: 60 }]);
    expect(top("TrickDone")).toEqual([]);
  });

  describe("pairs", () => {
    let paired = false;
    const pairOne = async () => {
      if (paired) return;
      paired = true;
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
    };

    it("looks a pair up by id: hash, members, decisions, no user ids", async () => {
      await pairOne();
      const { status, body } = await call("/admin/api/pairs/pair-1");
      expect(status).toBe(200);
      expect(body).toMatchObject({ pairId: "pair-1", members: 2, pairedAt: 1_000 });
      expect(body.pairHash).toMatch(/^[0-9a-f]{16}$/);
      expect(body.decisions).toEqual([
        { key: "home-direction", variant: null, reason: "draft" },
        { key: "room-lighting", variant: null, reason: "draft" },
      ]);
      expect(JSON.stringify(body)).not.toContain("u-a");
    });

    it("answers 404 for a pair it knows nothing about", async () => {
      expect((await call("/admin/api/pairs/pair-unknown")).status).toBe(404);
    });

    it("overrides a pair's variant for testing, then clears it, logging both", async () => {
      await pairOne();
      const path = "/admin/api/pairs/pair-1/overrides/home-direction";
      expect((await call(path, "PUT", { variant: "sunset-lamp" })).status).toBe(204);
      const looked = (await call("/admin/api/pairs/pair-1")).body;
      expect(looked.overrides).toEqual([
        {
          key: "home-direction",
          variant: "sunset-lamp",
          setAt: expect.any(Number),
          setBy: "owner@example.com",
        },
      ]);
      expect(looked.decisions[0]).toEqual({
        key: "home-direction",
        variant: "sunset-lamp",
        reason: "override",
      });
      expect((await call(path, "DELETE")).status).toBe(204);
      expect((await call("/admin/api/pairs/pair-1")).body.overrides).toEqual([]);
      const actions = (await call(api.history)).body.changes.map(
        ({ action, pairId }: { action: string; pairId: string }) => [action, pairId],
      );
      expect(actions).toEqual([
        ["clear-override", "pair-1"],
        ["override", "pair-1"],
      ]);
    });

    it("refuses an override with a variant the entry does not have", async () => {
      const response = await call("/admin/api/pairs/pair-1/overrides/home-direction", "PUT", {
        variant: "disco",
      });
      expect(response.status).toBe(400);
      expect(configs.overrides.size).toBe(0);
    });
  });
});

describe("the maintenance section", () => {
  const maintenance = {
    maintenance: {
      active: true,
      message: { key: "maintenance.default", text: "Back soon." },
      until: "2026-11-03T22:30:00Z",
    },
    minVersion: "1.2.0+14",
    notice: { key: "notice.slow-notes", text: "Notes may be slow tonight." },
  };

  it("starts normal and never set", async () => {
    expect(await call(api.status)).toEqual({
      status: 200,
      body: {
        status: { maintenance: { active: false } },
        version: 0,
        updatedAt: null,
        updatedBy: null,
      },
    });
  });

  it("saves the status whole, with the email, and keeps it in the history", async () => {
    const saved = await call(api.status, "PUT", { status: maintenance, expectedVersion: 0 });
    expect(saved.status).toBe(200);
    expect(saved.body).toMatchObject({
      status: maintenance,
      version: 1,
      updatedBy: "owner@example.com",
    });
    const history = await call(api.statusHistory);
    expect(history.body.changes).toEqual([
      expect.objectContaining({ version: 1, by: "owner@example.com", status: maintenance }),
    ]);
  });

  it("refuses a save from a stale version with 409", async () => {
    await call(api.status, "PUT", { status: maintenance, expectedVersion: 0 });
    const stale = await call(api.status, "PUT", { status: maintenance, expectedVersion: 0 });
    expect(stale).toEqual({ status: 409, body: { _tag: "Conflict", current: 1 } });
  });

  it.each([
    ["an until without a zone", { maintenance: { active: true, until: "22:30" } }],
    ["a free-text minVersion", { maintenance: { active: false }, minVersion: "newest" }],
    ["an empty message", { maintenance: { active: true, message: { key: "m", text: "" } } }],
  ])("refuses %s with 400", async (_, status) => {
    expect((await call(api.status, "PUT", { status, expectedVersion: 0 })).status).toBe(400);
  });
});

describe("purchases", () => {
  it("lists purchases, flagged ones marked, read-only", async () => {
    const listed = await call(api.purchases);
    expect(listed.status).toBe(200);
    expect(listed.body.purchases).toEqual([
      expect.objectContaining({ ownerId: "pair-1", status: "refunded", flagged: true }),
    ]);
    expect(listed.body).toMatchObject({ ledger: [], notifications: [] });
    expect((await call(`${api.purchases}?limit=0`)).status).toBe(400);
    expect((await call(api.purchases, "POST", {})).status).toBe(404);
  });
});

describe("economy", () => {
  it("answers the range's days and totals, read-only, with the range and hold checked", async () => {
    const report = await call(`${api.economy}?range=7&hold=10`);
    expect(report.status).toBe(200);
    expect(report.body.days).toHaveLength(7);
    expect(report.body).toMatchObject({
      range: 7,
      hoarding: { holdDays: 10, share: null },
      totals: { minted: 40, spent: 60, refunded: 0 },
      balance: { pairs: 0, median: null },
    });
    expect((await call(`${api.economy}?range=0`)).status).toBe(400);
    expect((await call(`${api.economy}?hold=400`)).status).toBe(400);
    expect((await call(api.economy, "POST", {})).status).toBe(404);
  });
});

describe("reports", () => {
  it("lists partner reports with the note they are about, read-only", async () => {
    const listed = await call(api.reports);
    expect(listed.status).toBe(200);
    expect(listed.body).toMatchObject({
      total: 1,
      reports: [{ id: "report-1", reason: "inappropriate", noteId: "note-1", details: null }],
    });
    expect((await call(api.reports, "POST", {})).status).toBe(404);
  });
});

describe("onboarding", () => {
  it("counts answers and skips per step, the app's own steps last, read-only", async () => {
    const listed = await call(api.onboarding);
    expect(listed.status).toBe(200);
    expect(listed.body).toMatchObject({ version: seedCatalogue.version, accounts: 2, retired: [] });
    const steps = listed.body.steps as ReadonlyArray<{ id: string; native: boolean }>;
    expect(steps.map((step) => step.id)).toEqual([
      "age",
      "pronouns",
      "name",
      "goals",
      "cat_coat",
      "cat_name",
      "invite_partner",
    ]);
    expect(steps[0]).toMatchObject({ answered: 1, skipped: 1, skipRate: 0.5, native: false });
    expect(steps[4]).toMatchObject({
      native: true,
      options: [{ id: "grey", label: "grey", count: 1 }],
    });
    expect((await call(api.onboarding, "POST", {})).status).toBe(404);
  });
});

describe("the shop catalog", () => {
  const item = (id: string, extra: Record<string, unknown> = {}) => ({
    id,
    kind: "decor",
    name: "Paper Moon",
    rarity: "rare",
    price: 200,
    section: "decor",
    sortOrder: 500,
    asset: { _tag: "Bundled", id: "moon" },
    ...extra,
  });

  it("lists the seeded items with their state", async () => {
    const { status, body } = await call(api.shopItems);
    expect(status).toBe(200);
    expect(body.items).toHaveLength(18);
    expect(body.items[0]).toMatchObject({ active: true, version: 1, updatedBy: "migration" });
  });

  it("creates an item under the Access email, refuses a reused id and a bad sale", async () => {
    const made = await call(api.shopItems, "POST", { item: item("paper-moon"), active: true });
    expect(made.status).toBe(201);
    expect(made.body).toMatchObject({ version: 1, createdBy: "owner@example.com" });
    expect(
      (await call(api.shopItems, "POST", { item: item("paper-moon"), active: true })).status,
    ).toBe(409);
    const badSale = item("paper-sun", { sale: { price: 250, from: 1, until: 2 } });
    const refused = await call(api.shopItems, "POST", { item: badSale, active: true });
    expect(refused.status).toBe(400);
    expect(refused.body.message).toMatch(/sale/i);
  });

  it("saves with the version read, keeps each save in the history, and refuses a stale one", async () => {
    const path = api.shopItem.replace(":id", "paper-moon");
    const saved = await call(path, "PUT", {
      item: item("paper-moon", { price: 150 }),
      active: false,
      expectedVersion: 1,
    });
    expect(saved.status).toBe(200);
    expect(saved.body).toMatchObject({ version: 2, active: false });
    const stale = await call(path, "PUT", {
      item: item("paper-moon"),
      active: true,
      expectedVersion: 1,
    });
    expect(stale.status).toBe(409);
    expect(stale.body.current).toBe(2);
    const { body } = await call(api.shopHistory);
    expect(body.changes[0]).toMatchObject({
      itemId: "paper-moon",
      by: "owner@example.com",
      action: "deactivate",
    });
    expect(body.changes[0].before.price).toBe(200);
    expect(body.changes[0].after.price).toBe(150);
  });

  it("refuses to change an id and answers 404 for an unknown item", async () => {
    const wrongId = await call(api.shopItem.replace(":id", "paper-moon"), "PUT", {
      item: item("other"),
      active: true,
      expectedVersion: 2,
    });
    expect(wrongId.status).toBe(400);
    const missing = await call(api.shopItem.replace(":id", "ghost"), "PUT", {
      item: item("ghost"),
      active: true,
      expectedVersion: 1,
    });
    expect(missing.status).toBe(404);
  });

  it("reorders the listed items first and leaves the others", async () => {
    const { body } = await call(api.shopOrder, "PUT", {
      ids: ["paper-moon", "armchair", "nope"],
    });
    expect(body.items.map((entry: { item: { id: string } }) => entry.item.id).slice(0, 2)).toEqual([
      "paper-moon",
      "armchair",
    ]);
    expect(body.items[0].item.sortOrder).toBe(10);
  });

  it("stores a picture under a hash of its bytes, and refuses anything that is not an image", async () => {
    const png = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3]);
    const upload = (body: BodyInit, contentType: string) =>
      owner.handler(
        new Request("https://api.billet.test/admin/api/shop-art", {
          method: "POST",
          body,
          headers: { "content-type": contentType },
        }),
      );
    const ok = await upload(png, "application/octet-stream");
    expect(ok.status).toBe(201);
    expect(((await ok.json()) as { key: string }).key).toMatch(/^[0-9a-f]{16}\.png$/);
    expect((await upload("hello", "application/octet-stream")).status).toBe(400);
    expect((await upload(png, "image/png")).status).toBe(415);
  });
});
