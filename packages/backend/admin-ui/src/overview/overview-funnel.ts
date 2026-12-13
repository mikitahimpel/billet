import type { BarRow } from "../ui/chart.ts";
import { formatNumber, formatPercent } from "../ui/format.ts";
import type { OverviewFunnelStep } from "@billet/contracts-admin-api/analytics";

export interface FunnelStepRate extends OverviewFunnelStep {
  /** This step's count over the last step before it that has one; null without a count. */
  readonly fromPrevious: number | null;
}

/** A step with no count (installs, which App Store Connect counts) gets no rate, and the step
 * after it compares with the last step that has one. */
export const funnelRates = (
  steps: ReadonlyArray<OverviewFunnelStep>,
): ReadonlyArray<FunnelStepRate> => {
  let before: OverviewFunnelStep | null = null;
  return steps.map((step) => {
    if (step.count === null) return { ...step, fromPrevious: null };
    const base = before?.count ?? null;
    const fromPrevious = base === null || base === 0 ? null : step.count / base;
    before = step;
    return { ...step, fromPrevious };
  });
};

/** Whether anyone has reached the funnel at all. */
export const funnelStarted = (steps: ReadonlyArray<OverviewFunnelStep>): boolean =>
  steps.some((step) => step.count !== null && step.count > 0);

/** The funnel as bars, each as long as its share of the largest step. */
export const funnelRows = (steps: ReadonlyArray<OverviewFunnelStep>): ReadonlyArray<BarRow> => {
  const rated = funnelRates(steps);
  const top = Math.max(1, ...rated.map((step) => step.count ?? 0));
  return rated.map((step) => {
    const notes = [
      step.fromPrevious === null ? null : `${formatPercent(step.fromPrevious)} from step before`,
      step.note ?? null,
    ].filter((note): note is string => note !== null);
    return {
      label: step.label,
      share: step.count === null ? null : step.count / top,
      value: formatNumber(step.count),
      ...(notes.length === 0 ? {} : { note: notes.join(" · ") }),
    };
  });
};
