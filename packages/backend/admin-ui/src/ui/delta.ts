import type { Direction } from "./chart.ts";

/** A change smaller than this, in percent or points, reads as "no change". */
const FLAT_CHANGE = 0.05;
/** Under 10% a change keeps one decimal; above it a decimal is noise. */
const DECIMALS_BELOW = 10;

export interface Delta {
  readonly direction: Direction | "none";
  readonly text: string;
}

const deltaOf = (change: number, text: string): Delta =>
  Math.abs(change) < FLAT_CHANGE
    ? { direction: "flat", text: "no change" }
    : { direction: change > 0 ? "up" : "down", text: `${change > 0 ? "+" : "−"}${text}` };

/** A count's change in percent against the span before; `none` when a side is missing. */
export const countDelta = (current: number | null, previous: number | null): Delta => {
  if (current === null || previous === null) return { direction: "none", text: "no earlier data" };
  if (previous === 0) {
    return current === 0
      ? { direction: "flat", text: "no change" }
      : { direction: "none", text: "new this period" };
  }
  const change = ((current - previous) / previous) * 100;
  const size = Math.abs(change);
  const text = `${size.toFixed(size < DECIMALS_BELOW ? 1 : 0).replace(/\.0$/, "")}%`;
  return deltaOf(change, text);
};

/** A share's change in points against the span before; `none` when a side is missing. */
export const shareDelta = (
  current: number | null | undefined,
  previous: number | null | undefined,
): Delta => {
  if (current === null || current === undefined || previous === null || previous === undefined) {
    return { direction: "none", text: "no earlier data" };
  }
  const change = (current - previous) * 100;
  return deltaOf(change, `${Math.abs(change).toFixed(1).replace(/\.0$/, "")} pts`);
};

/** A delta for a stat tile, which shows none when there is nothing to compare. */
export const tileDelta = (delta: Delta) =>
  delta.direction === "none" ? undefined : { text: delta.text, direction: delta.direction };
