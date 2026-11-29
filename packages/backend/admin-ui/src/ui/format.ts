import type { Direction } from "./chart.ts";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const MINUTES_PER_HOUR = 60;
const MINUTES_PER_DAY = 24 * MINUTES_PER_HOUR;
/** A change smaller than this, in percent or points, reads as "no change". */
const FLAT_CHANGE = 0.05;
/** Under 10% a change keeps one decimal; above it a decimal is noise. */
const DECIMALS_BELOW = 10;

/** "Nov 3" for a UTC day like "2026-11-03". */
export const dayLabel = (day: string): string => {
  const [, month = "1", date = "1"] = day.split("-");
  return `${MONTHS[Number(month) - 1] ?? ""} ${Number(date)}`;
};

/** A count with thousands separators; "—" when there is none. */
export const formatNumber = (value: number | null | undefined, digits = 2): string =>
  value === null || value === undefined
    ? "—"
    : value.toLocaleString("en-US", { maximumFractionDigits: digits });

/** A 0–1 share as "42.5%", without a trailing ".0". */
export const formatShare = (share: number | null | undefined, digits = 1): string =>
  share === null || share === undefined
    ? "—"
    : `${(share * 100).toFixed(digits).replace(/\.0$/, "")}%`;

/** A 95% interval as "38–47%". */
export const formatInterval = (interval: { readonly low: number; readonly high: number }): string =>
  `${formatShare(interval.low, 0)}–${formatShare(interval.high, 0)}`;

/** Milliseconds as "under 1 min", "45 min", "3 h 5 min" or "2 d 4 h". */
export const formatDuration = (ms: number | null): string => {
  if (ms === null) return "—";
  const minutes = Math.round(ms / 60_000);
  if (minutes < 1) return "under 1 min";
  const days = Math.floor(minutes / MINUTES_PER_DAY);
  const hours = Math.floor((minutes % MINUTES_PER_DAY) / MINUTES_PER_HOUR);
  const rest = minutes % MINUTES_PER_HOUR;
  if (days > 0) return hours > 0 ? `${days} d ${hours} h` : `${days} d`;
  if (hours > 0) return rest > 0 ? `${hours} h ${rest} min` : `${hours} h`;
  return `${rest} min`;
};

export interface Delta {
  readonly direction: Direction | "none";
  readonly text: string;
}

const signed = (change: number, text: string): Delta =>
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
  return signed(change, text);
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
  return signed(change, `${Math.abs(change).toFixed(1).replace(/\.0$/, "")} pts`);
};

/** A delta for a stat tile, which shows none when there is nothing to compare. */
export const tileDelta = (delta: Delta) =>
  delta.direction === "none" ? undefined : { text: delta.text, direction: delta.direction };
