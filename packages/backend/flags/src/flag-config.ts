import { Schema } from "effect";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { EpochMillis } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { defineExperiment, type Experiment } from "./experiments.ts";
import { FlagConfig } from "@billet/contracts-domain/flag-config";

/** A `flag_configs` row: the live configuration of one registry entry. */
export const StoredFlagConfig = Schema.Struct({
  key: ExperimentKey,
  config: FlagConfig,
  /** Starts at 1 and goes up by one per save, so two editors cannot overwrite each other. */
  version: Schema.Int,
  updatedAt: EpochMillis,
  /** The Cloudflare Access identity (email) of whoever saved it. */
  updatedBy: Schema.String,
});
export type StoredFlagConfig = typeof StoredFlagConfig.Type;


/** A variant forced on one pair, for testing on the owner's own phones. */
export const PairOverride = Schema.Struct({
  pairId: PairId,
  experimentKey: ExperimentKey,
  variant: VariantId,
  setAt: EpochMillis,
  setBy: Schema.String,
});
export type PairOverride = typeof PairOverride.Type;

/** The configuration a registry entry starts with, before anyone edits it. */
export const configOf = (experiment: Experiment): FlagConfig => ({
  description: experiment.description,
  weights: Object.fromEntries(experiment.variants.map(({ id, weight }) => [id, weight])),
  default: experiment.default,
  exposure: experiment.exposure,
  status: experiment.status,
  killed: experiment.killed,
  targeting: experiment.targeting,
});

/** The config must weigh exactly the entry's variants, so it can neither add a variant the app
 * lacks nor drop one. */
export const applyConfig = (
  entry: Experiment,
  config: FlagConfig,
): { readonly experiment: Experiment } | { readonly error: string } => {
  const ids = entry.variants.map(({ id }) => id as string);
  const given = Object.keys(config.weights);
  const unknown = given.filter((id) => !ids.includes(id));
  if (unknown.length > 0) return { error: `unknown variants: ${unknown.join(", ")}` };
  const missing = ids.filter((id) => !given.includes(id));
  if (missing.length > 0) return { error: `missing variants: ${missing.join(", ")}` };
  try {
    return {
      experiment: defineExperiment({
        key: entry.key,
        kind: entry.kind,
        description: config.description,
        // Registry order, so assignment walks the variants the same way whatever the JSON order.
        variants: Object.fromEntries(ids.map((id) => [id, config.weights[id as VariantId] ?? 0])),
        default: config.default,
        exposure: config.exposure,
        status: config.status,
        killed: config.killed,
        targeting: config.targeting,
      }),
    };
  } catch (error) {
    return { error: error instanceof Error ? error.message : "invalid configuration" };
  }
};

/** A stored row for an unknown key, or one that no longer fits its entry (a variant removed in
 * code), is ignored: that entry keeps its registry configuration. */
export const effectiveExperiments = (
  registry: ReadonlyArray<Experiment>,
  stored: ReadonlyArray<StoredFlagConfig>,
): ReadonlyArray<Experiment> => {
  const byKey = new Map(stored.map((row) => [row.key, row.config]));
  return registry.map((entry) => {
    const config = byKey.get(entry.key);
    if (config === undefined) return entry;
    const applied = applyConfig(entry, config);
    return "experiment" in applied ? applied.experiment : entry;
  });
};
