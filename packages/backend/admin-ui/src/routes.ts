import { Route } from "@effect/ui";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Effect, Schema } from "effect";
import { BreakdownText, JourneyRange } from "@billet/contracts-admin-api/journeys";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  TrendSplit,
} from "@billet/contracts-admin-api/trends";

/** The spans the Overview and In the app compare, as `GET /admin/api/overview?days=` takes them. */
export const DayRange = Schema.Literals(["7", "30", "90"]);
export type DayRange = typeof DayRange.Type;

/** An unknown value in the URL falls back to the default the server would use, 30 days. */
const daysSearch = { days: DayRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("30"))) };

/** What counts as retained on day N; `bothNote` at day 7 is the north star. */
export const RetentionMode = Schema.Literals(["both", "either", "bothNote"]);
export type RetentionMode = typeof RetentionMode.Type;

/** The alphabets the Worker checks these filters against; anything else is left out of the URL. */
const ExperimentKeyText = Schema.String.check(Schema.isPattern(/^[a-z0-9]+(?:-[a-z0-9]+)*$/));
const VariantFilter = Schema.String.check(
  Schema.isPattern(/^[a-z0-9]+(?:-[a-z0-9]+)*=[a-z0-9]+(?:-[a-z0-9]+)*$/),
);
const BuildFilter = Schema.String.check(
  Schema.isPattern(/^(?:unknown|\d{1,4}(?:\.\d{1,4}){0,3}(?:\+\d{1,8})?)$/),
);

export const AdminRoute = Route.union({
  Flags: Route.make("/admin/flags"),
  Flag: Route.make("/admin/flags/:key", { params: { key: ExperimentKey } }),
  Overview: Route.make("/admin/", { search: daysSearch }),
  Events: Route.make("/admin/events", { search: daysSearch }),
  Event: Route.make("/admin/events/:name", {
    params: { name: Schema.String },
    search: daysSearch,
  }),
  Retention: Route.make("/admin/retention", {
    search: {
      mode: RetentionMode.pipe(Schema.withDecodingDefaultKey(Effect.succeed("both"))),
      variant: Schema.optional(VariantFilter),
      version: Schema.optional(BuildFilter),
    },
  }),
  Features: Route.make("/admin/features", {
    search: { split: Schema.optional(ExperimentKeyText) },
  }),
  Journeys: Route.make("/admin/journeys"),
  /** Before `Journey`, which would read "draft" as an id. `journey` is the draft as JSON; the
   * Worker checks it and says why it refuses one. */
  JourneyDraft: Route.make("/admin/journeys/draft", {
    search: {
      journey: Schema.optional(Schema.String),
      range: JourneyRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("90"))),
    },
  }),
  Journey: Route.make("/admin/journeys/:id", {
    params: { id: Schema.String },
    search: {
      range: JourneyRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("90"))),
      breakdown: Schema.optional(BreakdownText),
    },
  }),
  Experiments: Route.make("/admin/experiments"),
  Experiment: Route.make("/admin/experiments/:key", { params: { key: ExperimentKey } }),
  Audit: Route.make("/admin/audit"),
  Maintenance: Route.make("/admin/maintenance"),
  Pairs: Route.make("/admin/pairs"),
  Pair: Route.make("/admin/pairs/:pairId", { params: { pairId: PairId } }),
  Shop: Route.make("/admin/shop"),
  /** Before `ShopItem`, which would read "new" as an id. */
  ShopNew: Route.make("/admin/shop/new"),
  ShopItem: Route.make("/admin/shop/:id", { params: { id: Schema.String } }),
  WebFlows: Route.make("/admin/web-flows"),
  /** Before `WebFlow`, which would read "new" as a slug. */
  WebFlowNew: Route.make("/admin/web-flows/new"),
  WebFlow: Route.make("/admin/web-flows/:slug", {
    params: { slug: Schema.String },
    search: daysSearch,
  }),
  Purchases: Route.make("/admin/purchases"),
  Reports: Route.make("/admin/reports"),
  Review: Route.make("/admin/review"),
  Onboarding: Route.make("/admin/onboarding"),
  /** `key` names the experiment when `split` is `variant`; the page asks for no split without it. */
  Trends: Route.make("/admin/trends", {
    search: {
      event: Schema.String.pipe(Schema.withDecodingDefaultKey(Effect.succeed("AppOpened"))),
      metric: TrendMetric.pipe(Schema.withDecodingDefaultKey(Effect.succeed("count"))),
      interval: TrendInterval.pipe(Schema.withDecodingDefaultKey(Effect.succeed("day"))),
      range: TrendRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("90"))),
      split: TrendSplit.pipe(Schema.withDecodingDefaultKey(Effect.succeed("none"))),
      key: Schema.optional(ExperimentKeyText),
    },
  }),
  /** Any other path under the panel's base; the app replaces it with the Overview. */
  NotFound: Route.make("/admin/*"),
});
export type AdminRoute = typeof AdminRoute.Type;

/** For `Router.patchSearch`: each range, mode or filter picked is its own history entry, so Back
 * returns to the one before. */
export const pushHistory = { history: "push" } as const;
