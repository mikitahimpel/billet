import type { FlowStepTotals } from "@billet/contracts-admin-api/flows";

/** The events the results table shows, in the order a visitor meets them. */
export const RESULT_EVENTS = [
  ["viewed", "Viewed"],
  ["answered", "Answered"],
  ["continued", "Continued"],
  ["skipped", "Skipped"],
  ["left", "Left"],
  ["checkout-started", "Checkout"],
  ["paid", "Paid"],
  ["app-claimed", "Claimed"],
] as const;

/** A count as shown: "too few" under 5, "—" where no one did it. */
export const countText = (totals: FlowStepTotals, event: string): string => {
  if (!(event in totals.events)) return "—";
  const count = totals.events[event];
  return count === null || count === undefined ? "too few" : String(count);
};

/** The options of a step, most chosen first; "too few" ones last. */
export const optionsText = (totals: FlowStepTotals): string =>
  totals.options
    .toSorted((a, b) => (b.count ?? -1) - (a.count ?? -1))
    .map(({ option, count }) => `${option} ${count === null ? "too few" : count}`)
    .join(" · ");

/** The versions in the counts, newest first, for a heading per version. */
export const versionsOf = (steps: ReadonlyArray<FlowStepTotals>): ReadonlyArray<number> =>
  [...new Set(steps.map(({ version }) => version))].toSorted((a, b) => b - a);
