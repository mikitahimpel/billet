import { Schema } from "effect";

export const Interval = Schema.Struct({ low: Schema.Number, high: Schema.Number });
export type Interval = typeof Interval.Type;

/** `share` and `interval` are absent while `of` is 0. */
export const Share = Schema.Struct({
  of: Schema.Number,
  count: Schema.Number,
  share: Schema.optional(Schema.Number),
  interval: Schema.optional(Interval),
});
export type Share = typeof Share.Type;

/** A share with its 95% Wilson interval. */
export const BoundedShare = Schema.Struct({
  count: Schema.Number,
  of: Schema.Number,
  share: Schema.Number,
  low: Schema.Number,
  high: Schema.Number,
});
export type BoundedShare = typeof BoundedShare.Type;

export const Estimate = Schema.Struct({
  value: Schema.Number,
  low: Schema.Number,
  high: Schema.Number,
});
export type Estimate = typeof Estimate.Type;

export const Day = Schema.String.check(Schema.isPattern(/^\d{4}-\d{2}-\d{2}$/));
export type Day = typeof Day.Type;

export const ExperimentKeyText = Schema.String.check(
  Schema.isPattern(/^[a-z0-9]+(?:-[a-z0-9]+)*$/),
);
export type ExperimentKeyText = typeof ExperimentKeyText.Type;

export const Limit = (maximum: number) =>
  Schema.Int.check(Schema.isBetween({ minimum: 1, maximum }));
