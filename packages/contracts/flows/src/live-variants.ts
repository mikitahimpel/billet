import { Schema } from "effect";
import { FlowVersion } from "./web-api.ts";

const WEIGHT_MAX = 100;
const VARIANTS_MAX = 4;

/** One published version a visitor may be given, with its whole-number share. */
export const LiveVariant = Schema.Struct({
  version: FlowVersion,
  weight: Schema.Int.check(Schema.isBetween({ minimum: 1, maximum: WEIGHT_MAX })),
});
export type LiveVariant = typeof LiveVariant.Type;

/** One version alone, or an A/B test of a few, each version once. */
export const LiveVariants = Schema.Array(LiveVariant).check(
  Schema.isMinLength(1),
  Schema.isMaxLength(VARIANTS_MAX),
  Schema.makeFilter(
    (variants) =>
      new Set(variants.map(({ version }) => version)).size === variants.length ||
      "each version may be live once",
  ),
);
