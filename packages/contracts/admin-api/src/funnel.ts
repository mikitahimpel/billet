import { Schema, SchemaTransformation } from "effect";
import { ClientEventName, ServerEventName } from "@billet/contracts-domain/metrics";
import { ExperimentKeyText } from "./share.ts";

/** Every event name a person can have, once each: `PickTonightMatched` is in both lists.
 * `AccountDeleted` has no person once it happens. */
export const funnelEventNames: ReadonlyArray<string> = [
  ...new Set([
    ...ServerEventName.literals.filter((name) => name !== "AccountDeleted"),
    ...ClientEventName.literals,
  ]),
];

export const EventName = Schema.String.check(
  Schema.makeFilter((name) => funnelEventNames.includes(name) || `${name} is not an event`),
);
export type EventName = typeof EventName.Type;

export const FunnelWindow = Schema.Literals(["day", "1d", "7d"]);
export type FunnelWindow = typeof FunnelWindow.Type;

export const FunnelUnit = Schema.Literals(["pair", "person"]);
export type FunnelUnit = typeof FunnelUnit.Type;

export const FunnelRange = Schema.Literals(["7", "30", "90", "all"]);
export type FunnelRange = typeof FunnelRange.Type;

export const FunnelSteps = Schema.Array(EventName).check(
  Schema.makeFilter(
    (steps) =>
      (steps.length >= 2 && steps.length <= 6 && new Set(steps).size === steps.length) ||
      "a funnel has 2 to 6 different steps",
  ),
);
export type FunnelSteps = typeof FunnelSteps.Type;

/** `NoteSent,NoteOpened` in a query string. */
export const FunnelStepsFromCommas = Schema.String.pipe(
  Schema.decodeTo(
    FunnelSteps,
    SchemaTransformation.transform({
      decode: (text: string): ReadonlyArray<string> => text.split(","),
      encode: (steps: ReadonlyArray<string>) => steps.join(","),
    }),
  ),
);
export type FunnelStepsFromCommas = typeof FunnelStepsFromCommas.Type;

export const FunnelDefinition = Schema.Struct({
  steps: FunnelSteps,
  window: FunnelWindow,
  unit: FunnelUnit,
});
export type FunnelDefinition = typeof FunnelDefinition.Type;

export const FunnelQuery = {
  steps: FunnelStepsFromCommas,
  window: FunnelWindow,
  unit: FunnelUnit,
  range: Schema.optional(FunnelRange),
  split: Schema.optional(ExperimentKeyText),
};

/** Counts are null when they rest on fewer than 5 pairs or people. */
export const FunnelStep = Schema.Struct({
  name: Schema.String,
  count: Schema.NullOr(Schema.Number),
  fromPrevious: Schema.NullOr(
    Schema.Struct({ share: Schema.Number, low: Schema.Number, high: Schema.Number }),
  ),
  fromFirst: Schema.NullOr(Schema.Number),
  /** Milliseconds. */
  medianFromPrevious: Schema.NullOr(Schema.Number),
});
export type FunnelStep = typeof FunnelStep.Type;

export const FunnelGroup = Schema.Struct({
  variant: Schema.NullOr(Schema.String),
  entered: Schema.NullOr(Schema.Number),
  steps: Schema.Array(FunnelStep),
});
export type FunnelGroup = typeof FunnelGroup.Type;

export const FunnelResult = Schema.Struct({
  today: Schema.String,
  definition: FunnelDefinition,
  range: FunnelRange,
  from: Schema.NullOr(Schema.String),
  split: Schema.NullOr(Schema.String),
  groups: Schema.Array(FunnelGroup),
  experiments: Schema.Array(Schema.String),
}).annotate({ identifier: "FunnelResult" });
export type FunnelResult = typeof FunnelResult.Type;

export const SavedFunnel = Schema.Struct({
  id: Schema.String,
  name: Schema.String,
  definition: FunnelDefinition,
  createdAt: Schema.Number,
  createdBy: Schema.String,
});
export type SavedFunnel = typeof SavedFunnel.Type;

/** With the names a step may be. */
export const SavedFunnels = Schema.Struct({
  funnels: Schema.Array(SavedFunnel),
  events: Schema.Array(Schema.String),
}).annotate({ identifier: "SavedFunnels" });
export type SavedFunnels = typeof SavedFunnels.Type;
