import { Route } from "@effect/ui";
import { FunnelRange, FunnelUnit, FunnelWindow } from "@billet/backend-admin/admin-funnel";
import {
  TrendInterval,
  TrendMetric,
  TrendRange,
  TrendSplit,
} from "@billet/backend-admin/admin-trends";
import { ExperimentKey } from "@billet/contracts-domain/flags";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Effect, Schema } from "effect";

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
  Flags: Route.make("/admin/next/"),
  Flag: Route.make("/admin/next/flags/:key", { params: { key: ExperimentKey } }),
  Overview: Route.make("/admin/next/overview", { search: daysSearch }),
  Events: Route.make("/admin/next/events", { search: daysSearch }),
  Event: Route.make("/admin/next/events/:name", {
    params: { name: Schema.String },
    search: daysSearch,
  }),
  Retention: Route.make("/admin/next/retention", {
    search: {
      mode: RetentionMode.pipe(Schema.withDecodingDefaultKey(Effect.succeed("both"))),
      variant: Schema.optional(VariantFilter),
      version: Schema.optional(BuildFilter),
    },
  }),
  Features: Route.make("/admin/next/features", {
    search: { split: Schema.optional(ExperimentKeyText) },
  }),
  /** `steps` is the names joined by commas, as the API takes them; the page checks each. */
  Funnels: Route.make("/admin/next/funnels", {
    search: {
      steps: Schema.optional(Schema.String),
      window: FunnelWindow.pipe(Schema.withDecodingDefaultKey(Effect.succeed("7d"))),
      unit: FunnelUnit.pipe(Schema.withDecodingDefaultKey(Effect.succeed("pair"))),
      range: FunnelRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("90"))),
      split: Schema.optional(ExperimentKeyText),
    },
  }),
  Experiments: Route.make("/admin/next/experiments"),
  Experiment: Route.make("/admin/next/experiments/:key", { params: { key: ExperimentKey } }),
  Audit: Route.make("/admin/next/audit"),
  Maintenance: Route.make("/admin/next/maintenance"),
  Pairs: Route.make("/admin/next/pairs"),
  Pair: Route.make("/admin/next/pairs/:pairId", { params: { pairId: PairId } }),
  Shop: Route.make("/admin/next/shop"),
  /** Before `ShopItem`, which would read "new" as an id. */
  ShopNew: Route.make("/admin/next/shop/new"),
  ShopItem: Route.make("/admin/next/shop/:id", { params: { id: Schema.String } }),
  Purchases: Route.make("/admin/next/purchases"),
  Reports: Route.make("/admin/next/reports"),
  Review: Route.make("/admin/next/review"),
  Onboarding: Route.make("/admin/next/onboarding"),
  /** `key` names the experiment when `split` is `variant`; the page asks for no split without it. */
  Trends: Route.make("/admin/next/trends", {
    search: {
      event: Schema.String.pipe(Schema.withDecodingDefaultKey(Effect.succeed("AppOpened"))),
      metric: TrendMetric.pipe(Schema.withDecodingDefaultKey(Effect.succeed("count"))),
      interval: TrendInterval.pipe(Schema.withDecodingDefaultKey(Effect.succeed("day"))),
      range: TrendRange.pipe(Schema.withDecodingDefaultKey(Effect.succeed("90"))),
      split: TrendSplit.pipe(Schema.withDecodingDefaultKey(Effect.succeed("none"))),
      key: Schema.optional(ExperimentKeyText),
    },
  }),
  /** Only under the panel's base: the router leaves any path it can't parse to the browser, so
   * the old panel's links load it in full. */
  NotFound: Route.make("/admin/next/*"),
});
export type AdminRoute = typeof AdminRoute.Type;

/** For `Router.patchSearch`: each range, mode or filter picked is its own history entry, so Back
 * returns to the one before, as the old panel's hash links did. */
export const pushHistory = { history: "push" } as const;

/** Pages not ported yet open in the old panel, which keeps its hash routes. */
export const oldPanel = (hash = "") => `/admin/${hash === "" ? "" : `#/${hash}`}`;
