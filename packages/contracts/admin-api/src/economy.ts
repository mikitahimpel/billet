import { Schema } from "effect";
import { Limit } from "./share.ts";

/** `range` days back from today; `hold` is N days of a pair's typical earnings. */
export const EconomyQuery = {
  range: Schema.optional(Limit(90)),
  hold: Schema.optional(Limit(365)),
};

export const SourceFigures = Schema.Struct({
  source: Schema.String,
  credited: Schema.Number,
  debited: Schema.Number,
  entries: Schema.Number,
});
export type SourceFigures = typeof SourceFigures.Type;

/** Null under 5 pairs. */
export const BalanceSpread = Schema.Struct({
  pairs: Schema.Number,
  median: Schema.NullOr(Schema.Number),
  p90: Schema.NullOr(Schema.Number),
  negative: Schema.NullOr(Schema.Number),
});
export type BalanceSpread = typeof BalanceSpread.Type;

export const CapHitRate = Schema.Record(Schema.String, Schema.NullOr(Schema.Number));
export type CapHitRate = typeof CapHitRate.Type;

export const EconomyDay = Schema.Struct({
  day: Schema.String,
  minted: Schema.Number,
  spent: Schema.Number,
  refunded: Schema.Number,
  bySource: Schema.Array(SourceFigures),
  pairs: Schema.Number,
  balance: BalanceSpread,
  capHitRate: CapHitRate,
});
export type EconomyDay = typeof EconomyDay.Type;

export const EconomyReport = Schema.Struct({
  range: Schema.Number,
  from: Schema.String,
  to: Schema.String,
  days: Schema.Array(EconomyDay),
  totals: Schema.Struct({
    minted: Schema.Number,
    spent: Schema.Number,
    refunded: Schema.Number,
    bySource: Schema.Array(SourceFigures),
  }),
  balance: BalanceSpread,
  hoarding: Schema.Struct({
    holdDays: Schema.Number,
    pairs: Schema.Number,
    share: Schema.NullOr(Schema.Number),
    typicalDailyEarn: Schema.NullOr(Schema.Number),
  }),
  capHitRate: CapHitRate,
  caps: Schema.Record(Schema.String, Schema.Number),
  tooFew: Schema.Number,
}).annotate({ identifier: "EconomyReport" });
export type EconomyReport = typeof EconomyReport.Type;
