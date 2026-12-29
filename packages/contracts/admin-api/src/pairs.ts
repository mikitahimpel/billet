import { Schema } from "effect";
import { PairId } from "@billet/contracts-domain/pair-id";

export const PairParams = { pairId: PairId };

export const FlagDecision = Schema.Struct({
  key: Schema.String,
  /** Absent when the experiment is not listed for the pair. */
  variant: Schema.optional(Schema.String),
  reason: Schema.Literals([
    "killed",
    "override",
    "draft",
    "stored",
    "stored-retired",
    "stopped",
    "not-targeted",
    "entered",
    "outside-exposure",
  ]),
});
export type FlagDecision = typeof FlagDecision.Type;

export const PairAssignment = Schema.Struct({
  key: Schema.String,
  variant: Schema.String,
  assignedAt: Schema.Number,
});
export type PairAssignment = typeof PairAssignment.Type;

export const PairOverrideRow = Schema.Struct({
  key: Schema.String,
  variant: Schema.String,
  setAt: Schema.Number,
  setBy: Schema.String,
});
export type PairOverrideRow = typeof PairOverrideRow.Type;

export const PairEventCount = Schema.Struct({ name: Schema.String, count: Schema.Number });
export type PairEventCount = typeof PairEventCount.Type;

export const PairDetail = Schema.Struct({
  pairId: PairId,
  /** The hash Basin stores the pair's events under (`pair_ref`). */
  pairHash: Schema.String,
  members: Schema.Number,
  pairedAt: Schema.NullOr(Schema.Number),
  assignments: Schema.Array(PairAssignment),
  overrides: Schema.Array(PairOverrideRow),
  /** Judged for an unknown build, so version targeting reads as not met. */
  decisions: Schema.Array(FlagDecision),
  events: Schema.Array(PairEventCount),
}).annotate({ identifier: "PairDetail" });
export type PairDetail = typeof PairDetail.Type;
