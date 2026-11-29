import type { TrendSplit } from "@billet/backend-admin/admin-trends";
import { type Series, type SeriesTone, splitTone } from "../ui/chart.ts";
import { dayLabel, formatNumber } from "../ui/format.ts";
import type { TrendEngine, TrendGroup, TrendsAnswer } from "./trends-api.ts";

export const METRICS = [
  { value: "count", label: "Count" },
  { value: "people", label: "Unique people" },
  { value: "pairs", label: "Unique pairs" },
  { value: "perPair", label: "Per pair" },
] as const;
export const INTERVALS = [
  { value: "day", label: "By day" },
  { value: "week", label: "By week" },
] as const;
export const RANGES = [
  { value: "30", label: "30 days" },
  { value: "90", label: "90 days" },
  { value: "180", label: "180 days" },
  { value: "365", label: "365 days" },
] as const;
export const PLAIN_SPLITS = [
  { value: "none", label: "No split" },
  { value: "version", label: "App version" },
  { value: "os", label: "System" },
] as const;

/** The first four groups get a total each; more would push the chart off the screen. */
export const TOTALS_SHOWN = 4;
/** "Per pair" is a ratio; two decimals tell 1.25 from 1.3. */
const PER_PAIR_DIGITS = 2;

export const metricLabel = (metric: string): string =>
  METRICS.find((entry) => entry.value === metric)?.label ?? metric;

export const formatTrend = (value: number | null, metric: string): string => {
  if (value === null) return "too few";
  return metric === "perPair" ? value.toFixed(PER_PAIR_DIGITS) : formatNumber(value, 0);
};

/** The split select's value: a plain split, or `variant:<key>`. */
export const splitValue = (split: TrendSplit, key: string | undefined): string =>
  split === "variant" ? `variant:${key ?? ""}` : split;

export const splitOf = (
  value: string,
): { readonly split: TrendSplit; readonly key: string | undefined } => {
  if (value.startsWith("variant:"))
    return { split: "variant", key: value.slice("variant:".length) };
  const plain = PLAIN_SPLITS.find((entry) => entry.value === value);
  return { split: plain?.value ?? "none", key: undefined };
};

/** A split by variant needs its experiment; without one the page asks for no split. */
export const effectiveSplit = (split: TrendSplit, key: string | undefined): TrendSplit =>
  split === "variant" && key === undefined ? "none" : split;

/** One line wears the accent; with a split a colour follows the group's name, and the groups
 * past the eighth share the grey `other`. */
export const toneOf = (groups: ReadonlyArray<TrendGroup>) => {
  const names = groups
    .map((group) => group.group)
    .filter((name) => name !== "other")
    .toSorted();
  return (group: string): SeriesTone => {
    if (group === "other") return "other";
    if (groups.length === 1) return "s1";
    return splitTone(names.indexOf(group));
  };
};

export const groupName = (group: string, metric: string): string =>
  group === "all" ? metricLabel(metric) : group;

/** The lines to draw: each group, and the period before as a dashed line behind a lone group. */
export const trendSeries = (answer: TrendsAnswer): ReadonlyArray<Series> => {
  const tone = toneOf(answer.groups);
  const lines = answer.groups.map((group) => ({
    name: groupName(group.group, answer.query.metric),
    tone: tone(group.group),
    values: group.points.map((point) => point.value),
  }));
  const lone = answer.groups.length === 1 ? answer.groups[0] : undefined;
  if (lone === undefined) return lines;
  const previous = {
    name: "Period before",
    tone: "s2" as const,
    values: lone.points.map((point) => point.previous),
  };
  return [...lines, previous];
};

export const pointLabels = (answer: TrendsAnswer): ReadonlyArray<string> =>
  (answer.groups[0]?.points ?? []).map((point) => dayLabel(point.start));

/** What the point under the pointer says, as the old panel wrote it. */
export const trendReadout = (answer: TrendsAnswer, index: number): string | null => {
  const first = answer.groups[0]?.points[index];
  if (first === undefined) return null;
  const { metric, interval } = answer.query;
  const when = `${interval === "week" ? "Week of " : ""}${dayLabel(first.start)}`;
  const values = answer.groups
    .map((group) => {
      const value = formatTrend(group.points[index]?.value ?? null, metric);
      return group.group === "all" ? value : `${group.group} ${value}`;
    })
    .join(" · ");
  const before =
    answer.groups.length === 1 ? ` (period before: ${formatTrend(first.previous, metric)})` : "";
  const engine = first.source === "analytics-engine" ? " · from Analytics Engine" : "";
  return `${when}: ${values}${before}${engine}`;
};

export const ENGINE_NOTES: Readonly<Record<TrendEngine, string>> = {
  used: "The last 90 days come from Analytics Engine, older days from D1.",
  unavailable:
    "All from D1: Analytics Engine can't be read from the panel (no read token), or didn't answer.",
  "not-applicable":
    "All from D1: Analytics Engine has no person, no variant, and none of the names the server " +
    "records, so it can't answer this.",
};

export const sourceLabel = (source: "d1" | "analytics-engine"): string =>
  source === "d1" ? "D1" : "Analytics Engine";
