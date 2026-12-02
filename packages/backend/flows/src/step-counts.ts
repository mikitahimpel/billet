import type { Flow, Step, StepId } from "@billet/contracts-flows/flow";
import type { ClientStepEvent, StepEvent } from "@billet/contracts-flows/web-api";
import type { CountIncrement, OptionCountRow, StepCountRow } from "./flow-run-store.ts";
import { isQuestion } from "@billet/contracts-flows/steps";

/** Below this a count, its share and the share after it are not shown (docs/analytics.md). */
export const MIN_SHOWN = 5;

export interface ClientEvent {
  readonly step: StepId;
  readonly event: ClientStepEvent;
  readonly options?: ReadonlyArray<string>;
}

/** Why an event cannot have happened on its step, or undefined when it fits. */
export const eventProblem = (step: Step, event: ClientEvent): string | undefined => {
  const options = event.options ?? [];
  switch (event.event) {
    case "viewed":
    case "left":
      return options.length === 0 ? undefined : `${event.event} carries no options`;
    case "continued":
    case "skipped":
      if (step._tag !== "Paywall") return `${event.event} happens on a paywall only`;
      return options.length === 0 ? undefined : `${event.event} carries no options`;
    case "answered":
      return answeredProblem(step, options);
  }
};

const answeredProblem = (step: Step, options: ReadonlyArray<string>): string | undefined => {
  if (!isQuestion(step)) {
    // The age answer is counted as answered, never as which range: no ages in the counts.
    if (step._tag === "AgeCheck") {
      return options.length === 0 ? undefined : "the age answer carries no options";
    }
    return `${step.id} is not a question`;
  }
  const known =
    step._tag === "Scale"
      ? Array.from({ length: step.points }, (_, index) => String(index + 1))
      : step.options.map((option) => option.id as string);
  const unknown = options.filter((option) => !known.includes(option));
  if (unknown.length > 0) return `${step.id} has no option ${unknown.join(", ")}`;
  if (options.length === 0) return `${step.id}: say which option was chosen`;
  return undefined;
};

export interface Increments {
  readonly steps: ReadonlyArray<CountIncrement>;
  readonly options: ReadonlyArray<CountIncrement>;
}

/** The counts a batch of a run's first-time events adds on `day`. */
export const incrementsOf = (
  flow: Flow,
  version: number,
  day: string,
  events: ReadonlyArray<ClientEvent>,
): Increments => ({
  steps: events.map((event) => ({
    flow: flow.slug,
    version,
    step: event.step,
    key: event.event,
    day,
    count: 1,
  })),
  options: events.flatMap((event) =>
    event.event === "answered"
      ? (event.options ?? []).map((option) => ({
          flow: flow.slug,
          version,
          step: event.step,
          key: option,
          day,
          count: 1,
        }))
      : [],
  ),
});

/** A count as the panel may show it: null when it is under `MIN_SHOWN`. */
export const shown = (count: number): number | null => (count >= MIN_SHOWN ? count : null);

export interface StepTotals {
  readonly version: number;
  readonly step: string;
  /** Each event's total over the range; null when too few. */
  readonly events: Readonly<Partial<Record<StepEvent, number | null>>>;
  readonly options: ReadonlyArray<{ readonly option: string; readonly count: number | null }>;
}

/** Totals per version and step over the rows' days, in the order the version lists its steps. */
export const stepTotals = (
  rows: ReadonlyArray<StepCountRow>,
  optionRows: ReadonlyArray<OptionCountRow>,
  stepOrder: (version: number) => ReadonlyArray<string>,
): ReadonlyArray<StepTotals> => {
  const totals = new Map<string, Map<StepEvent, number>>();
  const options = new Map<string, Map<string, number>>();
  const keyOf = (version: number, step: string) => `${version}\u0000${step}`;
  for (const row of rows) {
    const events = totals.get(keyOf(row.version, row.step)) ?? new Map<StepEvent, number>();
    events.set(row.event, (events.get(row.event) ?? 0) + row.count);
    totals.set(keyOf(row.version, row.step), events);
  }
  for (const row of optionRows) {
    const chosen = options.get(keyOf(row.version, row.step)) ?? new Map<string, number>();
    chosen.set(row.option, (chosen.get(row.option) ?? 0) + row.count);
    options.set(keyOf(row.version, row.step), chosen);
  }
  const versions = [...new Set(rows.map((row) => row.version))].toSorted((a, b) => b - a);
  return versions.flatMap((version) =>
    stepOrder(version)
      .filter((step) => totals.has(keyOf(version, step)))
      .map((step) => ({
        version,
        step,
        events: Object.fromEntries(
          [...(totals.get(keyOf(version, step)) ?? new Map<StepEvent, number>())].map(
            ([event, count]) => [event, shown(count)],
          ),
        ),
        options: [...(options.get(keyOf(version, step)) ?? new Map<string, number>())]
          .toSorted(([a], [b]) => a.localeCompare(b))
          .map(([option, count]) => ({ option, count: shown(count) })),
      })),
  );
};
