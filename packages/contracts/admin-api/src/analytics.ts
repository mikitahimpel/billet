import { Schema } from "effect";
import { BoundedShare, ExperimentKeyText, Share } from "./share.ts";

export const DayRange = Schema.Literals(["7", "30", "90"]);
export type DayRange = typeof DayRange.Type;

export const OverviewQuery = { days: Schema.optional(DayRange) };

/** `series` has one value per day of the range, oldest first; null where nothing divides. */
export const Stat = Schema.Struct({
  current: Schema.NullOr(Schema.Number),
  previous: Schema.NullOr(Schema.Number),
  series: Schema.Array(Schema.NullOr(Schema.Number)),
});
export type Stat = typeof Stat.Type;

export const ShareStat = Schema.Struct({ current: Share, previous: Share });
export type ShareStat = typeof ShareStat.Type;

export const DailyPoint = Schema.Struct({
  day: Schema.String,
  dau: Schema.Number,
  wau: Schema.Number,
  pairsCreated: Schema.Number,
  notes: Schema.Number,
  installs: Schema.Number,
});
export type DailyPoint = typeof DailyPoint.Type;

export const OverviewFunnelStep = Schema.Struct({
  step: Schema.Literals(["install", "signedIn", "paired", "firstNote", "secondDay"]),
  label: Schema.String,
  count: Schema.NullOr(Schema.Number),
  note: Schema.optional(Schema.String),
});
export type OverviewFunnelStep = typeof OverviewFunnelStep.Type;

export const Overview = Schema.Struct({
  today: Schema.String,
  range: Schema.Struct({
    days: Schema.Literals([7, 30, 90]),
    from: Schema.String,
    to: Schema.String,
    previousFrom: Schema.String,
    previousTo: Schema.String,
  }),
  stats: Schema.Struct({
    installs: Stat,
    dau: Stat,
    wau: Stat,
    newPairs: Stat,
    notesPerPairPerDay: Stat,
    pairCompletion: ShareStat,
    d1: ShareStat,
    d7: ShareStat,
  }),
  totals: Schema.Struct({ users: Schema.Number, pairs: Schema.Number, notes: Schema.Number }),
  daily: Schema.Array(DailyPoint),
  funnel: Schema.Array(OverviewFunnelStep),
  pairCompletion: Share,
  notesPerPairPerDay: Schema.Struct({ pairs: Schema.Number, mean: Schema.NullOr(Schema.Number) }),
  retention: Schema.Array(
    Schema.Struct({
      day: Schema.Number,
      eligible: Schema.Number,
      bothActive: Share,
      bothSentNote: Share,
    }),
  ),
}).annotate({ identifier: "Overview" });
export type Overview = typeof Overview.Type;

/** `key=variant`, and a build as the app sends it, or `unknown`. */
export const RetentionQuery = {
  variant: Schema.optional(
    Schema.String.check(Schema.isPattern(/^[a-z0-9]+(?:-[a-z0-9]+)*=[a-z0-9]+(?:-[a-z0-9]+)*$/)),
  ),
  version: Schema.optional(
    Schema.String.check(Schema.isPattern(/^(?:unknown|\d{1,4}(?:\.\d{1,4}){0,3}(?:\+\d{1,8})?)$/)),
  ),
};

/** `pending`: no pair reached the day; `too-few`: under 5 pairs; `partial`: some too young. */
export const RetentionCell = Schema.Union([
  Schema.Struct({ state: Schema.Literal("pending") }),
  Schema.Struct({ state: Schema.Literal("too-few") }),
  Schema.Struct({
    state: Schema.Literal("value"),
    count: Schema.Number,
    of: Schema.Number,
    share: Schema.Number,
    low: Schema.Number,
    high: Schema.Number,
    partial: Schema.Boolean,
  }),
]);
export type RetentionCell = typeof RetentionCell.Type;

export const RetentionCells = Schema.Array(RetentionCell);
export type RetentionCells = typeof RetentionCells.Type;

export const RetentionRow = Schema.Struct({
  /** The Monday (UTC) that starts the week, or `all`. */
  week: Schema.String,
  pairs: Schema.NullOr(Schema.Number),
  /** One cell per entry of `days`, per mode. */
  cells: Schema.Struct({ both: RetentionCells, either: RetentionCells, bothNote: RetentionCells }),
});
export type RetentionRow = typeof RetentionRow.Type;

export const RetentionGrid = Schema.Struct({
  today: Schema.String,
  days: Schema.Array(Schema.Number),
  filter: Schema.Struct({
    variant: Schema.NullOr(Schema.String),
    appVersion: Schema.NullOr(Schema.String),
  }),
  rows: Schema.Array(RetentionRow),
  options: Schema.Struct({
    variants: Schema.Array(Schema.Struct({ key: Schema.String, variant: Schema.String })),
    appVersions: Schema.Array(Schema.String),
  }),
}).annotate({ identifier: "RetentionGrid" });
export type RetentionGrid = typeof RetentionGrid.Type;

export const FeaturesQuery = { split: Schema.optional(ExperimentKeyText) };

/** Null when the pairs, or the active pairs, are fewer than 5. */
export const UsageCell = Schema.Struct({
  d7: Schema.NullOr(BoundedShare),
  d30: Schema.NullOr(BoundedShare),
});
export type UsageCell = typeof UsageCell.Type;

export const FeatureGroup = Schema.Struct({
  variant: Schema.NullOr(Schema.String),
  active: Schema.Struct({
    d7: Schema.NullOr(Schema.Number),
    d30: Schema.NullOr(Schema.Number),
  }),
});
export type FeatureGroup = typeof FeatureGroup.Type;

export const FeatureRow = Schema.Struct({
  area: Schema.String,
  /** Null for the area's "any of these" row. */
  event: Schema.NullOr(Schema.String),
  /** One per group, in the order of `groups`. */
  cells: Schema.Array(UsageCell),
});
export type FeatureRow = typeof FeatureRow.Type;

export const FeatureArea = Schema.Struct({ area: Schema.String, label: Schema.String });
export type FeatureArea = typeof FeatureArea.Type;

export const FeatureUsage = Schema.Struct({
  today: Schema.String,
  from: Schema.Struct({ d7: Schema.String, d30: Schema.String }),
  split: Schema.NullOr(Schema.String),
  groups: Schema.Array(FeatureGroup),
  areas: Schema.Array(FeatureArea),
  rows: Schema.Array(FeatureRow),
  experiments: Schema.Array(Schema.String),
}).annotate({ identifier: "FeatureUsage" });
export type FeatureUsage = typeof FeatureUsage.Type;
