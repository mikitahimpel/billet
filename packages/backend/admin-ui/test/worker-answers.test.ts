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
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { ListAudit } from "../src/audit/audit-api.ts";
import { GetAppEvents } from "../src/events/events-api.ts";
import { ListExperiments } from "../src/experiments/experiments-api.ts";
import { GetFeatures } from "../src/features/features-api.ts";
import { FlagHistory, ListFlags } from "../src/flags/flags-api.ts";
import { GetFunnel, ListSavedFunnels } from "../src/funnels/funnels-api.ts";
import { GetStatus, StatusHistory } from "../src/maintenance/status-api.ts";
import { GetOverview } from "../src/overview/overview-api.ts";
import { GetPair } from "../src/pairs/pairs-api.ts";
import { GetRetention } from "../src/retention/retention-api.ts";
import { GetMe } from "../src/shell/me-api.ts";
import { GetTrends } from "../src/trends/trends-api.ts";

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

/** A Worker with nothing saved and no events, or with the seed's pairs and one of every change. */
const makeWorker = (seeded: boolean) => {
  const seed = seeded ? makeSeed({ today, weeks: 4 }) : null;
  const configs = makeInMemoryFlagConfigRepository();
  const pairing = makeInMemoryPairingRepository();
  const appStatus = makeInMemoryAppStatusStore();
  const funnels = makeInMemoryFunnelStore();
  const routes = AdminRoutes.pipe(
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
              assignments: Effect.succeed(seed?.flags ?? []),
              userCount: Effect.succeed(seed?.users.length ?? 0),
              purchases: () => Effect.succeed({ purchases: [], ledger: [], notifications: [] }),
              economy: () => Effect.succeed({ days: [], pairDays: [] }),
              onboarding: Effect.succeed({ rows: [], accounts: 0 }),
              reports: () => Effect.succeed({ reports: [], total: 0 }),
              pair: () => Effect.succeed({ members: 2, pairedAt: seeded ? 1_000 : null }),
            }),
            Layer.succeed(FunnelStore, funnels.store),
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
  } as const;

  it.each(Object.keys(queries))("decodes %s", async (name) => {
    const exit = await ask(worker.client, queries[name as keyof typeof queries]);
    expect(exit._tag === "Success" ? "decoded" : JSON.stringify(exit.cause)).toBe("decoded");
  });

  it.skipIf(seeded)("reads a status that was never saved as version 0 with no author", async () => {
    const value = await valueOf(await ask(worker.client, queries.status));
    expect(value).toMatchObject({ version: 0, updatedAt: null, updatedBy: null });
  });

  it.skipIf(!seeded)("names the override's variant", async () => {
    const value = await valueOf(await ask(worker.client, queries.pair));
    expect(value).toMatchObject({
      _tag: "Found",
      pair: { overrides: [{ key: "home-layout", variant: variant("classic") }] },
    });
  });
});
