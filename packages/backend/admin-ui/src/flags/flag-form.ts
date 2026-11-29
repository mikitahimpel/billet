import { AgeBand } from "@billet/backend-flags/experiments";
import { FlagConfig } from "@billet/backend-flags/flag-config";
import { Result, Schema } from "effect";
import { SchemaParser } from "effect";
import { type Problem, problemsOf } from "../ui/schema-problems.ts";

/** What the person typed, kept as text so a half-typed number or version is never lost. */
export const FlagForm = Schema.Struct({
  description: Schema.String,
  weights: Schema.Record(Schema.String, Schema.String),
  defaultVariant: Schema.String,
  exposure: Schema.String,
  status: Schema.String,
  killed: Schema.Boolean,
  minAppVersion: Schema.String,
  maxAppVersion: Schema.String,
  ageBands: Schema.Array(AgeBand),
  pairedSince: Schema.String,
  pairIds: Schema.String,
});
export type FlagForm = typeof FlagForm.Type;

export const formOf = (config: FlagConfig): FlagForm => ({
  description: config.description,
  weights: Object.fromEntries(
    Object.entries(config.weights).map(([variant, weight]) => [variant, String(weight)]),
  ),
  defaultVariant: config.default,
  exposure: String(config.exposure),
  status: config.status,
  killed: config.killed,
  minAppVersion: config.targeting.minAppVersion ?? "",
  maxAppVersion: config.targeting.maxAppVersion ?? "",
  ageBands: config.targeting.ageBands ?? [],
  pairedSince: config.targeting.pairedSince ?? "",
  pairIds: (config.targeting.pairIds ?? []).join("\n"),
});

const WHOLE_NUMBER = /^\d+$/;

/** Anything but digits is left for the Schema to refuse, with its own message. */
const numberOf = (text: string): number | string =>
  WHOLE_NUMBER.test(text.trim()) ? Number(text.trim()) : text;

/** A blank text field means "no rule", so the key is left out, as the old panel sent it. */
const optionalText = (text: string) => (text.trim() === "" ? undefined : text.trim());

const linesOf = (text: string) =>
  text
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line !== "");

const targetingOf = (form: FlagForm) =>
  Object.fromEntries(
    Object.entries({
      minAppVersion: optionalText(form.minAppVersion),
      maxAppVersion: optionalText(form.maxAppVersion),
      ageBands: form.ageBands.length === 0 ? undefined : form.ageBands,
      pairedSince: optionalText(form.pairedSince),
      pairIds: linesOf(form.pairIds).length === 0 ? undefined : linesOf(form.pairIds),
    }).filter(([, value]) => value !== undefined),
  );

const decodeConfig = SchemaParser.decodeUnknownResult(FlagConfig);

/** The shared contract decides what is valid, so the page and the Worker cannot disagree. */
export const readForm = (form: FlagForm): Result.Result<FlagConfig, ReadonlyArray<Problem>> => {
  const decoded = decodeConfig(
    {
      description: form.description.trim(),
      weights: Object.fromEntries(
        Object.entries(form.weights).map(([variant, text]) => [variant, numberOf(text)]),
      ),
      default: form.defaultVariant,
      exposure: numberOf(form.exposure),
      status: form.status,
      killed: form.killed,
      targeting: targetingOf(form),
    },
    { errors: "all" },
  );
  return Result.mapError(decoded, problemsOf);
};

/** `pairedSince` as the minute now, which the server reads as UTC. */
export const pairedSinceAt = (at: number): string => `${new Date(at).toISOString().slice(0, 16)}Z`;
