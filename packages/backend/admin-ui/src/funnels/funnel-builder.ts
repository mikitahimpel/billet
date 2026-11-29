import { formatDuration, formatInterval, formatNumber, formatPercent } from "../ui/format.ts";
import type { FunnelGroup } from "./funnels-api.ts";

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

/** The steps in the URL, or the default without any. The server checks them and says why it
 * refuses a funnel, as the old panel let it. */
export const stepsOf = (text: string | undefined): ReadonlyArray<string> =>
  text === undefined ? DEFAULT_STEPS : text.split(",").filter((step) => step !== "");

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
      conversion: first ? "—" : from === null ? TOO_FEW : formatPercent(from.share),
      conversionTitle:
        first || from === null
          ? null
          : `95% interval ${formatInterval(from)}; ${formatPercent(step.fromFirst)} of step 1`,
      median: first ? "—" : step.count === null ? TOO_FEW : formatDuration(step.medianFromPrevious),
    };
  });
};

export const groupTitle = (group: FunnelGroup): string => group.variant ?? "Everyone";

/** The line under a group's name: how many did step 1, or that they are too few. */
export const unitNoun = (unit: string): string => (unit === "pair" ? "Pairs" : "People");

export const enteredText = (group: FunnelGroup, unit: string): string => {
  const noun = unitNoun(unit).toLowerCase();
  return group.entered === null
    ? `Under 5 ${noun}: too few`
    : `${formatNumber(group.entered, 0)} ${noun} did step 1`;
};
