import { Schema } from "effect";
import { ExperimentKey, VariantId } from "./flags.ts";
import { EpochMillis } from "./ids.ts";
import { PairId } from "./pair-id.ts";

/** `draft`: only pairs with an override; `running`: pairs enter as they read their flags and
 * keep their variant; `stopped`: nobody new enters, pairs already in keep theirs. */
export const ExperimentStatus = Schema.Literals(["draft", "running", "stopped"]);
export type ExperimentStatus = typeof ExperimentStatus.Type;

/** `experiment` compares variants on one primary metric; `flag` is a Labs setting rolled out
 * remotely, with no comparison. */
export const ExperimentKind = Schema.Literals(["experiment", "flag"]);
export type ExperimentKind = typeof ExperimentKind.Type;

/** Pairing allows 13–17 with 13–17 and 18+ with 18+. */
export const AgeBand = Schema.Literals(["13-17", "18+"]);
export type AgeBand = typeof AgeBand.Type;

/** `<marketing>` or `<marketing>+<build>`, as the app sends it: `1.2`, `1.2.0+14`. */
export const AppVersionBound = Schema.String.check(
  Schema.isPattern(/^\d{1,4}(\.\d{1,4}){0,3}(\+\d{1,8})?$/),
);

/** A UTC moment to the minute or finer, as the admin writes it: `2026-11-05T09:30Z`. */
export const PairedSince = Schema.String.check(
  Schema.isPattern(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?Z$/),
  Schema.makeFilter((value) => !Number.isNaN(Date.parse(value)) || "not a real moment"),
);

/** Every rule given must hold. A pair the rules leave out is not listed at all, so its app keeps
 * its built-in default. */
export const Targeting = Schema.Struct({
  /** Inclusive. A build that sent no version is left out by either bound. */
  minAppVersion: Schema.optional(AppVersionBound),
  maxAppVersion: Schema.optional(AppVersionBound),
  /** Pairs whose band is known and listed. Empty or absent: every pair, known band or not. */
  ageBands: Schema.optional(Schema.Array(AgeBand)),
  /** Set to the experiment's start to keep it to new pairs. A pair whose formation time is
   * unknown is left out. */
  pairedSince: Schema.optional(PairedSince),
  /** Only these pairs, for a test on the owner's own pair. Empty or absent: every pair. */
  pairIds: Schema.optional(Schema.Array(PairId).check(Schema.isMaxLength(200))),
});
export type Targeting = typeof Targeting.Type;

/** Key, kind and variant ids are fixed by the registry, because the app must contain every
 * variant. */
export const FlagConfig = Schema.Struct({
  description: Schema.String.check(Schema.isMaxLength(500)),
  /** Every variant id of the registry entry, each with a whole-number weight of 0 or more. */
  weights: Schema.Record(VariantId, Schema.Int.check(Schema.isGreaterThanOrEqualTo(0))),
  default: VariantId,
  exposure: Schema.Int.check(Schema.isBetween({ minimum: 0, maximum: 100 })),
  status: ExperimentStatus,
  killed: Schema.Boolean,
  targeting: Targeting,
});
export type FlagConfig = typeof FlagConfig.Type;

export const FlagChangeAction = Schema.Literals([
  "edit",
  "start",
  "stop",
  "kill",
  "unkill",
  "override",
  "clear-override",
]);
export type FlagChangeAction = typeof FlagChangeAction.Type;

/** One line of the history: who changed what, and the configuration before and after. */
export const FlagChange = Schema.Struct({
  id: Schema.Int,
  key: ExperimentKey,
  at: EpochMillis,
  by: Schema.String,
  action: FlagChangeAction,
  /** For an override: the pair it is for. */
  pairId: Schema.optional(PairId),
  before: Schema.NullOr(Schema.Unknown),
  after: Schema.NullOr(Schema.Unknown),
});
export type FlagChange = typeof FlagChange.Type;
