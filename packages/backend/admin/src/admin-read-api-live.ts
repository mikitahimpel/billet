import { Clock, Effect, Layer } from "effect";
import { Digest } from "effect/crypto";
import { HttpRouter, HttpServer, HttpServerResponse } from "effect/http";
import { HttpApiBuilder, HttpApiError } from "effect/http-api";
import { AdminReadApi } from "@billet/contracts-admin-api/admin-read-api";
import { NotFound, Refused, Unavailable } from "@billet/contracts-admin-api/errors";
import type { JourneyRange } from "@billet/contracts-admin-api/journeys";
import { journeyById, journeys, journeyTexts } from "@billet/contracts-journeys/journey-catalog";
import { type Journey, journeyEventNames } from "@billet/contracts-journeys/journey";
import { validateJourney } from "@billet/contracts-journeys/validate-journey";
import { Experiments, type Experiment } from "@billet/backend-flags/experiments";
import { configOf, type StoredFlagConfig } from "@billet/backend-flags/flag-config";
import { FlagConfigRepository } from "@billet/backend-flags/flag-config-repository";
import { FlagsRepository } from "@billet/backend-flags/flags-repository";
import { FlagsService } from "@billet/backend-flags/flags-service";
import { pairHashOf } from "@billet/backend-metrics/analytics";
import { addDays, buildReport } from "@billet/backend-metrics/funnel";
import { utcDay } from "@billet/backend-metrics/metrics";
import { OnboardingCatalogue } from "@billet/backend-onboarding/catalogue";
import { buildOnboardingStats } from "@billet/backend-onboarding/onboarding-stats";
import { ShopStore } from "@billet/backend-shop/shop-store";
import { AdminData } from "./admin-data.ts";
import { buildEconomyReport } from "./admin-economy.ts";
import { buildExperimentMetrics } from "./admin-experiment-metrics.ts";
import { buildFeatureUsage } from "./admin-features.ts";
import { breakdownByName, buildJourneyReport, journeyEventNamesOf } from "./journey-funnel.ts";
import { buildOverview } from "./admin-overview.ts";
import { buildRetentionGrid } from "./admin-retention.ts";
import { buildTrends } from "./admin-trends.ts";
import { AppStatusStore } from "./app-status-store.ts";
import { verdictOf } from "./experiment-verdict.ts";

const DEFAULT_OVERVIEW_DAYS = 30;
const DEFAULT_HISTORY_LIMIT = 100;
const DEFAULT_STATUS_HISTORY_LIMIT = 50;
const DEFAULT_PURCHASES_LIMIT = 200;
const DEFAULT_ECONOMY_RANGE = 30;

/** Nothing from a storage error reaches the client; it is logged here once. */
const orUnavailable = <A, E, R>(effect: Effect.Effect<A, E, R>) =>
  effect.pipe(
    Effect.catch((error) =>
      Effect.logError("admin read failed", error).pipe(
        Effect.andThen(Effect.fail(new Unavailable())),
      ),
    ),
  );

const today = Effect.map(Clock.currentTimeMillis, utcDay);

export const flagItemOf = (
  entry: Experiment,
  current: Experiment,
  stored: StoredFlagConfig | undefined,
) => ({
  key: entry.key,
  kind: entry.kind,
  variants: entry.variants.map(({ id }) => id),
  config: configOf(current),
  version: stored?.version ?? 0,
  updatedAt: stored?.updatedAt ?? null,
  updatedBy: stored?.updatedBy ?? null,
});

const Analytics = HttpApiBuilder.group(
  AdminReadApi,
  "analytics",
  Effect.fn(function* (handlers) {
    const data = yield* AdminData;

    /** The breakdown must be one the journey lists; the rows reach back as far as the range. */
    const journeyReport = Effect.fn(function* (
      journey: Journey,
      range: JourneyRange | undefined,
      breakdownText: string | undefined,
    ) {
      const breakdown =
        breakdownText === undefined ? undefined : breakdownByName(journey, breakdownText);
      if (breakdownText !== undefined && breakdown === undefined) {
        return yield* new Refused({ message: `${journey.id} has no breakdown ${breakdownText}` });
      }
      const day = yield* today;
      const chosen = range ?? "90";
      const [rows, flags] = yield* Effect.all([
        data.journeyEvents({
          names: journeyEventNamesOf(journey),
          from: chosen === "all" ? null : addDays(day, -Number(chosen) + 1),
          to: day,
        }),
        data.assignments,
      ]);
      const now = yield* Clock.currentTimeMillis;
      return buildJourneyReport(rows, flags, day, journey, { range: chosen, breakdown, now });
    });

    const overview = Effect.fn(function* (days: number) {
      const [events, rows, users, installs] = yield* Effect.all([
        data.events,
        data.assignments,
        data.userCount,
        data.installs,
      ]);
      return buildOverview(events, rows, users, yield* today, days, installs);
    });

    return handlers.handleAll({
      overview: ({ query }) =>
        overview(Number(query.days ?? DEFAULT_OVERVIEW_DAYS)).pipe(orUnavailable),
      retention: ({ query }) =>
        Effect.gen(function* () {
          const [key = "", chosen = ""] = query.variant?.split("=") ?? [];
          const [events, rows] = yield* Effect.all([data.events, data.assignments]);
          return buildRetentionGrid(events, rows, yield* today, {
            variant: query.variant === undefined ? undefined : { key, variant: chosen },
            appVersion: query.version,
          });
        }).pipe(orUnavailable),
      journeys: () => Effect.succeed({ journeys, events: journeyEventNames }),
      journey: ({ params, query }) =>
        Effect.gen(function* () {
          const journey = journeyById(params.id);
          if (journey === undefined) return yield* new NotFound();
          return yield* journeyReport(journey, query.range, query.breakdown);
        }).pipe(Effect.catchTag("AdminUnavailable", (error) => orUnavailable(Effect.fail(error)))),
      draftJourney: ({ query }) =>
        Effect.gen(function* () {
          const problems = validateJourney(query.journey, journeyTexts);
          const first = problems[0];
          if (first !== undefined) return yield* new Refused({ message: first.message });
          return yield* journeyReport(query.journey, query.range, query.breakdown);
        }).pipe(Effect.catchTag("AdminUnavailable", (error) => orUnavailable(Effect.fail(error)))),
      trends: ({ query }) =>
        Effect.gen(function* () {
          const day = yield* today;
          const [events, rows] = yield* Effect.all([data.events, data.assignments]);
          return buildTrends(events, rows, day, query);
        }).pipe(orUnavailable),
      features: ({ query }) =>
        Effect.gen(function* () {
          const [events, rows] = yield* Effect.all([data.events, data.assignments]);
          return buildFeatureUsage(events, rows, yield* today, { split: query.split });
        }).pipe(orUnavailable),
    });
  }),
);

const ExperimentsReads = HttpApiBuilder.group(
  AdminReadApi,
  "experiments",
  Effect.fn(function* (handlers) {
    const flags = yield* FlagsService;
    const configs = yield* FlagConfigRepository;
    const registry = yield* Experiments;
    const data = yield* AdminData;

    const items = Effect.gen(function* () {
      const stored = new Map((yield* configs.all).map((row) => [row.key, row]));
      const current = yield* flags.current;
      return registry.map((entry, index) =>
        flagItemOf(entry, current[index] ?? entry, stored.get(entry.key)),
      );
    });

    const experiments = Effect.gen(function* () {
      const [list, events, rows] = yield* Effect.all([items, data.events, data.assignments]);
      const day = yield* today;
      const report = buildReport(events, rows, day);
      const results = new Map(report.experiments.map((experiment) => [experiment.key, experiment]));
      const baselines = new Map(list.map((item) => [item.key, item.config.default]));
      const metrics = new Map(
        buildExperimentMetrics(events, rows, day, baselines).map((entry) => [entry.key, entry]),
      );
      return {
        items: list.map((item) => {
          const result = results.get(item.key);
          const more = metrics.get(item.key);
          return {
            ...item,
            results:
              result === undefined
                ? null
                : {
                    variants: result.variants,
                    caution: result.caution,
                    verdict: verdictOf(result.variants),
                    baseline: more?.baseline ?? null,
                    metrics: more?.metrics ?? [],
                    warnings: more?.warnings ?? [],
                  },
          };
        }),
      };
    });

    return handlers.handleAll({
      experiments: () => experiments.pipe(orUnavailable),
      flags: () => Effect.map(items, (list) => ({ items: list })).pipe(orUnavailable),
      flagHistory: ({ query }) =>
        Effect.map(configs.history(query.key, query.limit ?? DEFAULT_HISTORY_LIMIT), (changes) => ({
          changes,
        })).pipe(orUnavailable),
    });
  }),
);

const Pairs = HttpApiBuilder.group(
  AdminReadApi,
  "pairs",
  Effect.fn(function* (handlers) {
    const flags = yield* FlagsService;
    const configs = yield* FlagConfigRepository;
    const assignments = yield* FlagsRepository;
    const data = yield* AdminData;
    const digest = yield* Digest.Digest;

    return handlers.handleAll({
      pair: ({ params: { pairId } }) =>
        Effect.gen(function* () {
          const [found, stored, overrides, events] = yield* Effect.all([
            data.pair(pairId),
            assignments.find(pairId),
            configs.overridesOf(pairId),
            data.events,
          ]).pipe(orUnavailable);
          const own = events.filter((row) => row.pairId === pairId);
          if (found.members === 0 && stored.length === 0 && own.length === 0) {
            return yield* new NotFound();
          }
          const counts = new Map<string, number>();
          for (const row of own) counts.set(row.name, (counts.get(row.name) ?? 0) + row.count);
          // The pair's build is unknown here, so version targeting is judged as unknown.
          const decisions = yield* flags.explain(pairId, "unknown").pipe(orUnavailable);
          return {
            pairId,
            pairHash: yield* pairHashOf(pairId).pipe(Effect.provideService(Digest.Digest, digest)),
            members: found.members,
            pairedAt: found.pairedAt,
            assignments: stored.map(({ experimentKey, variant, assignedAt }) => ({
              key: experimentKey,
              variant,
              assignedAt,
            })),
            overrides: overrides.map(({ experimentKey, variant, setAt, setBy }) => ({
              key: experimentKey,
              variant,
              setAt,
              setBy,
            })),
            decisions,
            events: [...counts].map(([name, count]) => ({ name, count })),
          };
        }),
    });
  }),
);

const Operations = HttpApiBuilder.group(
  AdminReadApi,
  "operations",
  Effect.fn(function* (handlers) {
    const appStatus = yield* AppStatusStore;
    const data = yield* AdminData;
    const catalogue = yield* OnboardingCatalogue;

    return handlers.handleAll({
      status: () => appStatus.current.pipe(orUnavailable),
      statusHistory: ({ query }) =>
        Effect.map(appStatus.history(query.limit ?? DEFAULT_STATUS_HISTORY_LIMIT), (changes) => ({
          changes,
        })).pipe(orUnavailable),
      purchases: ({ query }) =>
        data.purchases(query.limit ?? DEFAULT_PURCHASES_LIMIT).pipe(orUnavailable),
      economy: ({ query }) =>
        Effect.gen(function* () {
          const range = query.range ?? DEFAULT_ECONOMY_RANGE;
          const day = yield* today;
          const rows = yield* data.economy(addDays(day, -(range - 1)));
          return buildEconomyReport({
            ...rows,
            today: day,
            range,
            ...(query.hold === undefined ? {} : { holdDays: query.hold }),
          });
        }).pipe(orUnavailable),
      onboarding: () =>
        Effect.map(data.onboarding, ({ rows, accounts }) =>
          buildOnboardingStats(catalogue.current, catalogue.native, rows, accounts),
        ).pipe(orUnavailable),
    });
  }),
);

const Shop = HttpApiBuilder.group(
  AdminReadApi,
  "shop",
  Effect.fn(function* (handlers) {
    const shop = yield* ShopStore;

    return handlers.handleAll({
      items: () => Effect.map(shop.all, (items) => ({ items })).pipe(orUnavailable),
      history: ({ query }) =>
        Effect.map(shop.history(query.limit ?? DEFAULT_HISTORY_LIMIT), (changes) => ({
          changes,
        })).pipe(orUnavailable),
    });
  }),
);

export const prefixedRouter = (prefix: string) =>
  Layer.effect(
    HttpRouter.HttpRouter,
    Effect.gen(function* () {
      const router = yield* HttpRouter.HttpRouter;
      return router.prefixed(prefix);
    }),
  );

/** Long enough to say which field is wrong, short enough for the panel's error line. */
const REFUSAL_MAX = 600;

const requestParts: ReadonlyArray<string> = ["Params", "Headers", "Query", "Payload"];

/**
 * HttpApi answers a request that doesn't decode with an empty 400; this answers the contract's
 * `Refused` instead, with what the Schema says, so the panel and the CLI can show why.
 */
export const RefuseMisshapenRequests = HttpRouter.use((router) =>
  router.addGlobalMiddleware((effect) =>
    effect.pipe(
      Effect.catchDefect((defect) => {
        if (!HttpApiError.HttpApiSchemaError.is(defect) || !requestParts.includes(defect.kind)) {
          return Effect.die(defect);
        }
        const message = `The ${defect.kind.toLowerCase()} doesn't fit: ${defect.cause.message}`;
        return Effect.succeed(
          HttpServerResponse.text(
            JSON.stringify({ _tag: "Refused", message: message.slice(0, REFUSAL_MAX) }),
            { status: 400, contentType: "application/json" },
          ),
        );
      }),
    ),
  ),
);

/** Who may call it is decided before routing, in `admin-fetch`. */
export const AdminReadRoutes = (prefix: string) =>
  Layer.mergeAll(
    HttpApiBuilder.layer(AdminReadApi).pipe(
      Layer.provide(Layer.mergeAll(Analytics, ExperimentsReads, Pairs, Operations, Shop)),
      Layer.provide(HttpServer.layerServices),
      Layer.provide(prefixedRouter(prefix)),
    ),
    RefuseMisshapenRequests,
  );
