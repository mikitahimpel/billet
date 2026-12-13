import { Schema } from "effect";
import { EventName } from "./funnel.ts";
import { ExperimentKeyText } from "./share.ts";

export const TrendMetric = Schema.Literals(["count", "people", "pairs", "perPair"]);
export type TrendMetric = typeof TrendMetric.Type;
export const TrendInterval = Schema.Literals(["day", "week"]);
export type TrendInterval = typeof TrendInterval.Type;
export const TrendRange = Schema.Literals(["30", "90", "180", "365"]);
export type TrendRange = typeof TrendRange.Type;
export const TrendSplit = Schema.Literals(["none", "variant", "version", "os"]);
export type TrendSplit = typeof TrendSplit.Type;

export const TrendQuery = Schema.Struct({
  event: EventName,
  metric: TrendMetric,
  interval: TrendInterval,
  range: TrendRange,
  split: TrendSplit,
  /** The experiment, for `split=variant`. */
  key: Schema.optional(ExperimentKeyText),
});
export type TrendQuery = typeof TrendQuery.Type;

export const TrendPoint = Schema.Struct({
  /** The day, or the Monday of the week. */
  start: Schema.String,
  /** Null when fewer than 5 pairs or people did it. */
  value: Schema.NullOr(Schema.Number),
  previous: Schema.NullOr(Schema.Number),
  source: Schema.Literals(["d1", "analytics-engine"]),
});
export type TrendPoint = typeof TrendPoint.Type;

export const TrendGroup = Schema.Struct({
  group: Schema.String,
  total: Schema.NullOr(Schema.Number),
  previousTotal: Schema.NullOr(Schema.Number),
  points: Schema.Array(TrendPoint),
});
export type TrendGroup = typeof TrendGroup.Type;

export const Trends = Schema.Struct({
  today: Schema.String,
  query: TrendQuery,
  from: Schema.String,
  previousFrom: Schema.String,
  engine: Schema.Literals(["used", "not-applicable", "unavailable"]),
  groups: Schema.Array(TrendGroup),
  experiments: Schema.Array(Schema.String),
}).annotate({ identifier: "Trends" });
export type Trends = typeof Trends.Type;
