/* Numbers as the old panel wrote them, so the two panels read the same during the port. */

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** "Nov 3" for a UTC day like "2026-11-03". */
export const dayLabel = (day: string): string => {
  const [, month = "1", date = "1"] = day.split("-");
  return `${MONTHS[Number(month) - 1] ?? ""} ${Number(date)}`;
};

/** "1,234.5"; a missing number is "—". */
export const formatNumber = (value: number | null, digits = 2): string =>
  value === null ? "—" : value.toLocaleString("en-US", { maximumFractionDigits: digits });

/** A 0–1 share as "42.5%", without a trailing ".0". */
export const formatPercent = (share: number | null, digits = 1): string =>
  share === null ? "—" : `${(share * 100).toFixed(digits).replace(/\.0$/, "")}%`;

/** A 95% interval of shares as "31%–48%". */
export const formatInterval = (
  interval: { readonly low: number; readonly high: number } | null,
): string =>
  interval === null
    ? "no interval yet"
    : `${formatPercent(interval.low, 0)}–${formatPercent(interval.high, 0)}`;

const MINUTE = 60_000;
const MINUTES_PER_HOUR = 60;
const MINUTES_PER_DAY = 1440;

/** A span of milliseconds as "2 d 3 h", "4 h 10 min" or "under 1 min". */
export const formatDuration = (ms: number | null): string => {
  if (ms === null) return "—";
  const minutes = Math.round(ms / MINUTE);
  if (minutes < 1) return "under 1 min";
  const days = Math.floor(minutes / MINUTES_PER_DAY);
  const hours = Math.floor((minutes % MINUTES_PER_DAY) / MINUTES_PER_HOUR);
  const rest = minutes % MINUTES_PER_HOUR;
  if (days > 0) return hours > 0 ? `${days} d ${hours} h` : `${days} d`;
  if (hours > 0) return rest > 0 ? `${hours} h ${rest} min` : `${hours} h`;
  return `${rest} min`;
};

/** "+3", "-2", "0": a ledger amount with its sign. */
export const signed = (value: number): string => (value > 0 ? `+${value}` : String(value));

const momentFormat = new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeStyle: "short" });

/** A moment in the reader's own zone, as "Nov 29, 2026, 2:30 PM"; nothing is "—". */
export const formatMoment = (ms: number | null): string =>
  ms === null ? "—" : momentFormat.format(ms);

/** A UTC instant such as `2026-11-03T22:30:00Z`, in the reader's zone. */
export const formatInstant = (iso: string | undefined): string =>
  iso === undefined ? "—" : formatMoment(Date.parse(iso));

/** At most `length` characters, the last one an ellipsis when it is cut. */
export const clip = (text: string, length = 60): string =>
  text.length > length ? `${text.slice(0, length - 1)}…` : text;
