import type { BarRow } from "../ui/chart.ts";
import { formatNumber, formatPercent } from "../ui/format.ts";
import {
  cell,
  mono,
  monoCell,
  numberCell,
  pill,
  type RecordRow,
  text,
  textCell,
} from "../ui/records.ts";
import type { OnboardingStats, OnboardingStepStats } from "@billet/contracts-admin-api/operations";

const KIND_LABELS: Readonly<Record<string, string>> = {
  Single: "one choice",
  Multi: "several choices",
  Range: "range",
  Text: "typed",
  OpenChoice: "one choice (app's list)",
};

/** A kind the panel doesn't know yet shows as the Worker names it. */
const kindLabel = (kind: string) => KIND_LABELS[kind] ?? kind;

export interface OnboardingSummary {
  readonly answered: number;
  readonly skipped: number;
  /** Skips over every answer or skip, across all steps; null before there is one. */
  readonly skipRate: number | null;
}

export const onboardingSummary = (answer: OnboardingStats): OnboardingSummary => {
  const answered = answer.steps.reduce((sum, step) => sum + step.answered, 0);
  const skipped = answer.steps.reduce((sum, step) => sum + step.skipped, 0);
  const reached = answered + skipped;
  return { answered, skipped, skipRate: reached === 0 ? null : skipped / reached };
};

export const stepRow = (step: OnboardingStepStats): RecordRow => ({
  key: step.id,
  search: `${step.id} ${step.title} ${kindLabel(step.kind)}`,
  tags: [],
  cells: [
    cell(step.id, mono(step.id), ...(step.native ? [pill("in the app")] : [])),
    textCell(step.title),
    textCell(kindLabel(step.kind)),
    numberCell(step.answered),
    numberCell(step.skipped),
    step.skipRate === null ? cell(null) : cell(step.skipRate, text(formatPercent(step.skipRate))),
  ],
});

export const retiredRow = (retired: {
  readonly stepId: string;
  readonly count: number;
}): RecordRow => ({
  key: retired.stepId,
  search: retired.stepId,
  tags: [],
  cells: [monoCell(retired.stepId), numberCell(retired.count)],
});

/** Typed answers are never counted by value, so they get no bars. */
export const hasPicks = (step: OnboardingStepStats): boolean => step.kind !== "Text";

/** One bar per option or range value, the longest the most picked. "Of answers" is over the
 * step's answers, so a `Multi` step's shares can add up to more than 100%. */
export const pickBars = (step: OnboardingStepStats): ReadonlyArray<BarRow> => {
  const picks =
    step.kind === "Range"
      ? step.values.map((v) => ({ label: String(v.value), count: v.count }))
      : step.options;
  const top = Math.max(1, ...picks.map((pick) => pick.count));
  return picks.map((pick) => ({
    label: pick.label,
    share: pick.count / top,
    value: formatNumber(pick.count),
    note: step.answered === 0 ? "—" : `${formatPercent(pick.count / step.answered)} of answers`,
  }));
};

export const anyPicked = (step: OnboardingStepStats): boolean =>
  pickBars(step).some((bar) => bar.share !== null && bar.share > 0);

export const stepCounts = (step: OnboardingStepStats): string =>
  `${formatNumber(step.answered)} answered · ${formatNumber(step.skipped)} skipped${
    step.kind === "Multi" ? " · one answer can pick several" : ""
  }`;
