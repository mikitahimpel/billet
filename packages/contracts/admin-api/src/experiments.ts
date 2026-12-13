import { Schema } from "effect";
import { ExperimentKind, FlagChange, FlagConfig } from "@billet/contracts-domain/flag-config";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { Estimate, Limit, Share } from "./share.ts";

export const FlagItem = Schema.Struct({
  key: ExperimentKey,
  kind: ExperimentKind,
  variants: Schema.Array(VariantId),
  config: FlagConfig,
  version: Schema.Int,
  updatedAt: Schema.NullOr(Schema.Number),
  updatedBy: Schema.NullOr(Schema.String),
});
export type FlagItem = typeof FlagItem.Type;

export const FlagList = Schema.Struct({ items: Schema.Array(FlagItem) }).annotate({
  identifier: "FlagList",
});
export type FlagList = typeof FlagList.Type;

export const FlagHistoryQuery = {
  key: Schema.optional(ExperimentKey),
  limit: Schema.optional(Limit(500)),
};

export const FlagHistory = Schema.Struct({ changes: Schema.Array(FlagChange) }).annotate({
  identifier: "FlagHistory",
});
export type FlagHistory = typeof FlagHistory.Type;

export const VariantReport = Schema.Struct({
  variant: Schema.String,
  pairs: Schema.Number,
  /** Both partners sent a note on day 7, over the pairs that reached it. */
  northStar: Share,
  /** Milliseconds. */
  medianToFirstNote: Schema.optional(Schema.Number),
});
export type VariantReport = typeof VariantReport.Type;

/** `ahead` only when the leader's interval overlaps no other. */
export const Verdict = Schema.Struct({
  kind: Schema.Literals(["no-data", "overlap", "ahead"]),
  leader: Schema.NullOr(Schema.String),
  small: Schema.Boolean,
  text: Schema.String,
});
export type Verdict = typeof Verdict.Type;

/** `better` or `worse` only when the difference's interval leaves out zero. */
export const VariantMetric = Schema.Struct({
  variant: Schema.String,
  pairs: Schema.Number,
  estimate: Schema.NullOr(Estimate),
  vsBaseline: Schema.NullOr(Estimate),
  change: Schema.NullOr(Schema.Literals(["better", "worse", "unclear"])),
});
export type VariantMetric = typeof VariantMetric.Type;

export const ExperimentMetric = Schema.Struct({
  id: Schema.String,
  label: Schema.String,
  description: Schema.String,
  role: Schema.Literals(["secondary", "guardrail"]),
  unit: Schema.Literals(["share", "perDay"]),
  status: Schema.Literals(["ready", "waiting"]),
  waitingFor: Schema.NullOr(Schema.String),
  variants: Schema.Array(VariantMetric),
});
export type ExperimentMetric = typeof ExperimentMetric.Type;

export const GuardrailWarning = Schema.Struct({
  metric: Schema.String,
  variant: Schema.String,
  text: Schema.String,
});
export type GuardrailWarning = typeof GuardrailWarning.Type;

export const ExperimentResults = Schema.Struct({
  variants: Schema.Array(VariantReport),
  caution: Schema.String,
  verdict: Verdict,
  baseline: Schema.NullOr(Schema.String),
  metrics: Schema.Array(ExperimentMetric),
  warnings: Schema.Array(GuardrailWarning),
});
export type ExperimentResults = typeof ExperimentResults.Type;

export const ExperimentItem = Schema.Struct({
  ...FlagItem.fields,
  /** Null while no pair is in the experiment. */
  results: Schema.NullOr(ExperimentResults),
});
export type ExperimentItem = typeof ExperimentItem.Type;

export const ExperimentList = Schema.Struct({ items: Schema.Array(ExperimentItem) }).annotate({
  identifier: "ExperimentList",
});
export type ExperimentList = typeof ExperimentList.Type;
