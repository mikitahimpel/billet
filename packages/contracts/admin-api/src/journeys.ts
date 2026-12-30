import { Schema } from "effect";
import { Journey } from "@billet/contracts-journeys/journey";

/** Step 1 in the last 7, 30 or 90 days, or all time. */
export const JourneyRange = Schema.Literals(["7", "30", "90", "all"]);
export type JourneyRange = typeof JourneyRange.Type;

/** `app_version`, `os`, `experiment:<key>`…: one of the journey's `breakdowns`, by name. */
export const BreakdownText = Schema.String.check(
  Schema.isPattern(/^(experiment:)?[a-z0-9][a-z0-9_-]{0,39}$/),
);

export const JourneyParams = {
  id: Schema.String.check(Schema.isPattern(/^[a-z0-9][a-z0-9-]{0,39}$/)),
};

export const JourneyQuery = {
  range: Schema.optional(JourneyRange),
  breakdown: Schema.optional(BreakdownText),
};

/** A journey that is not in the catalog yet, as JSON, for the builder. */
export const DraftJourneyQuery = {
  journey: Schema.fromJsonString(Journey),
  range: Schema.optional(JourneyRange),
  breakdown: Schema.optional(BreakdownText),
};

export const JourneyList = Schema.Struct({
  journeys: Schema.Array(Journey),
  /** The names a step may be. */
  events: Schema.Array(Schema.String),
}).annotate({ identifier: "JourneyList" });
export type JourneyList = typeof JourneyList.Type;

/** Counts are null when they rest on fewer than 5 pairs or people. */
export const JourneyStepResult = Schema.Struct({
  id: Schema.String,
  label: Schema.String,
  /** False for a `separate` step: counted on its own, not the same people as the steps before. */
  linked: Schema.Boolean,
  count: Schema.NullOr(Schema.Number),
  /** Of the linked step before, with its 95% interval; null for step 1, a hidden count or a
   * separate step. */
  fromPrevious: Schema.NullOr(
    Schema.Struct({ share: Schema.Number, low: Schema.Number, high: Schema.Number }),
  ),
  fromFirst: Schema.NullOr(Schema.Number),
  /** A separate step's count over the linked step before it: two counts, not a conversion. */
  ratioToPrevious: Schema.NullOr(Schema.Number),
  /** Milliseconds, over those who reached this step. */
  medianFromPrevious: Schema.NullOr(Schema.Number),
  medianFromFirst: Schema.NullOr(Schema.Number),
});
export type JourneyStepResult = typeof JourneyStepResult.Type;

export const JourneyGroup = Schema.Struct({
  /** The breakdown's value, or null for everyone. */
  value: Schema.NullOr(Schema.String),
  entered: Schema.NullOr(Schema.Number),
  /** Of `entered`, how many have a window that has not closed yet, so may still go on. */
  stillOpen: Schema.NullOr(Schema.Number),
  steps: Schema.Array(JourneyStepResult),
});
export type JourneyGroup = typeof JourneyGroup.Type;

export const JourneyReport = Schema.Struct({
  journey: Journey,
  today: Schema.String,
  range: JourneyRange,
  /** The first day step 1 may fall on, or null for all time. */
  from: Schema.NullOr(Schema.String),
  breakdown: Schema.NullOr(Schema.String),
  /** Everyone first, then each value of the breakdown, largest first. */
  groups: Schema.Array(JourneyGroup),
  /** Some person did one thing more often than the query keeps; a step may be placed late. */
  capped: Schema.Boolean,
}).annotate({ identifier: "JourneyReport" });
export type JourneyReport = typeof JourneyReport.Type;
