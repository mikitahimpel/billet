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

export const PairDetail = Schema.Struct({
  pairId: PairId,
  /** The hash Analytics Engine stores the pair's events under. */
  pairHash: Schema.String,
  members: Schema.Number,
  pairedAt: Schema.NullOr(Schema.Number),
  assignments: Schema.Array(
    Schema.Struct({ key: Schema.String, variant: Schema.String, assignedAt: Schema.Number }),
  ),
  overrides: Schema.Array(
    Schema.Struct({
      key: Schema.String,
      variant: Schema.String,
      setAt: Schema.Number,
      setBy: Schema.String,
    }),
  ),
  /** Judged for an unknown build, so version targeting reads as not met. */
  decisions: Schema.Array(FlagDecision),
  events: Schema.Array(Schema.Struct({ name: Schema.String, count: Schema.Number })),
}).annotate({ identifier: "PairDetail" });
export type PairDetail = typeof PairDetail.Type;
