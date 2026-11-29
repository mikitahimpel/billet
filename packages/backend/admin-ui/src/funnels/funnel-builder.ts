import type { FunnelGroup } from "./funnels-api.ts";
import { formatDuration, formatNumber, formatShare } from "../ui/format.ts";

/** The funnel the page opens with, as the old panel did. */
export const DEFAULT_STEPS: ReadonlyArray<string> = ["PairClaimed", "NoteSent", "WidgetAdded"];
export const MIN_STEPS = 2;
export const MAX_STEPS = 6;

export const WINDOWS = [
  { value: "day", label: "Same day" },
  { value: "1d", label: "Within 1 day" },
  { value: "7d", label: "Within 7 days" },
] as const;
export const UNITS = [
  { value: "pair", label: "Pairs" },
  { value: "person", label: "People" },
] as const;
export const RANGES = [
  { value: "7", label: "7 days" },
  { value: "30", label: "30 days" },
  { value: "90", label: "90 days" },
  { value: "all", label: "All time" },
] as const;

/** The steps in the URL, or the default when they are missing or not a funnel of the closed
 * list: 2 to 6 different names. */
export const stepsOf = (
  text: string | undefined,
  events: ReadonlyArray<string> | null,
): ReadonlyArray<string> => {
  if (text === undefined) return DEFAULT_STEPS;
  const steps = text.split(",").filter((step) => step !== "");
  const known = events === null || steps.every((step) => events.includes(step));
  const sized = steps.length >= MIN_STEPS && steps.length <= MAX_STEPS;
  return known && sized && new Set(steps).size === steps.length ? steps : DEFAULT_STEPS;
};

export const replaceStep = (steps: ReadonlyArray<string>, index: number, name: string) =>
  steps.map((step, at) => (at === index ? name : step));

export const removeStep = (steps: ReadonlyArray<string>, index: number) =>
  steps.length > MIN_STEPS ? steps.filter((_, at) => at !== index) : steps;

/** Adds the first name of the list not in the funnel yet. */
export const addStep = (steps: ReadonlyArray<string>, events: ReadonlyArray<string>) => {
  const next = events.find((event) => !steps.includes(event));
  return steps.length < MAX_STEPS && next !== undefined ? [...steps, next] : steps;
};

export interface FunnelRow {
  readonly label: string;
  /** Of step 1, for the bar; null when the count is hidden. */
  readonly bar: number | null;
  readonly count: string;
  readonly conversion: string;
  readonly conversionTitle: string | null;
  readonly median: string;
}

const TOO_FEW = "too few";

/** One group's steps as rows: counts, conversion from the step before and median time. */
export const funnelRows = (group: FunnelGroup): ReadonlyArray<FunnelRow> => {
  const top = Math.max(1, group.steps[0]?.count ?? 0);
  return group.steps.map((step, index) => {
    const first = index === 0;
    const from = step.fromPrevious;
    return {
      label: `${index + 1}. ${step.name}`,
      bar: step.count === null ? null : step.count / top,
      count: step.count === null ? TOO_FEW : formatNumber(step.count, 0),
      conversion: first ? "—" : from === null ? TOO_FEW : formatShare(from.share),
      conversionTitle:
        first || from === null
          ? null
          : `95% interval ${formatShare(from.low, 0)}–${formatShare(from.high, 0)}; ` +
            `${formatShare(step.fromFirst)} of step 1`,
      median: first ? "—" : step.count === null ? TOO_FEW : formatDuration(step.medianFromPrevious),
    };
  });
};

/** The line under a group's name: how many did step 1, or that they are too few. */
export const enteredText = (group: FunnelGroup, unit: string): string => {
  const noun = unit === "pair" ? "pairs" : "people";
  return group.entered === null
    ? `Under 5 ${noun}: too few`
    : `${formatNumber(group.entered, 0)} ${noun} did step 1`;
};
