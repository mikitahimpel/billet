import type {
  JourneyGroup,
  JourneyRange,
  JourneyReport,
  JourneyStepResult,
} from "@billet/contracts-admin-api/journeys";
import { millisOf } from "@billet/contracts-journeys/duration";
import {
  type Breakdown,
  breakdownName,
  type EventField,
  type Journey,
  type JourneyStep,
  type StepFilter,
} from "@billet/contracts-journeys/journey";
import { addDays, type FlagRow, wilson } from "@billet/backend-metrics/funnel";
import { minimumGroup } from "./admin-retention.ts";
import type { JourneyEventRow } from "./journey-sql.ts";

// One journey's funnel from its event rows: who entered at step 1, who reached each later step in
// order (or in any order) within the window, how long it took, and the same per breakdown value.

/** Past this many values a breakdown folds the smallest into "other", as Trends does. */
const maxGroups = 8;
const otherGroup = "other";
const unknownValue = "unknown";
const claimEvent = "PairClaimed";

/** The names a journey needs from Basin: its steps', and the pair claims when it reads pairs. */
export const journeyEventNamesOf = (journey: Journey): ReadonlyArray<string> => {
  const names = new Set(journey.steps.flatMap(({ events }) => events));
  if (needsMembership(journey)) names.add(claimEvent);
  return [...names];
};

const experimentOf = (breakdown: Breakdown | undefined) =>
  breakdown !== undefined && typeof breakdown !== "string" ? breakdown.experiment : undefined;

/** A person's pair matters for a step by the pair and for an experiment's variant. */
const needsMembership = (journey: Journey): boolean =>
  journey.key === "account" &&
  (journey.steps.some(({ by }) => by === "pair") ||
    journey.breakdowns.some((one) => experimentOf(one) !== undefined));

const fieldOf = (row: JourneyEventRow, field: EventField): string => {
  switch (field) {
    case "detail":
      return row.detail;
    case "app_version":
      return row.appVersion;
    case "os":
      return row.os;
    case "platform":
      return row.platform;
    case "source":
    case "utm_source":
    case "utm_medium":
    case "utm_campaign":
    case "referrer":
      return "";
  }
};

const holds = (row: JourneyEventRow, filter: StepFilter): boolean => {
  const value = fieldOf(row, filter.field);
  if ("is" in filter) return value === filter.is;
  if ("in" in filter) return filter.in.includes(value);
  if ("notIn" in filter) return !filter.notIn.includes(value);
  return value.startsWith(filter.prefix);
};

export const stepMatches = (step: JourneyStep, row: JourneyEventRow): boolean =>
  step.events.includes(row.name) && (step.where ?? []).every((filter) => holds(row, filter));

interface Unit {
  readonly entry: JourneyEventRow;
  /** Per step, the moment reached; undefined from the first step not reached. */
  readonly reached: ReadonlyArray<number | undefined>;
  readonly deadline: number;
  readonly pairId: string;
}

/** Each person's pairs, with the moment they joined each. */
const membershipsOf = (rows: ReadonlyArray<JourneyEventRow>) => {
  const pairs = new Map<string, Array<{ pairId: string; at: number }>>();
  for (const row of rows) {
    if (row.name !== claimEvent || row.userId === "" || row.pairId === "") continue;
    const list = pairs.get(row.userId) ?? [];
    list.push({ pairId: row.pairId, at: row.at });
    pairs.set(row.userId, list);
  }
  for (const list of pairs.values()) list.sort((a, b) => a.at - b.at);
  return pairs;
};

/** The moments a unit did a step, earliest first. */
type Occurrences = ReadonlyArray<number>;

const occurrencesOf = (
  journey: Journey,
  rows: ReadonlyArray<JourneyEventRow>,
  memberships: ReadonlyMap<string, ReadonlyArray<{ pairId: string; at: number }>>,
) => {
  const byStep = journey.steps.map((step) => {
    const units = new Map<string, Array<number>>();
    const add = (unit: string, at: number) => {
      const list = units.get(unit) ?? [];
      list.push(at);
      units.set(unit, list);
    };
    const byPair = new Map<string, Array<number>>();
    for (const row of rows) {
      if (!stepMatches(step, row)) continue;
      if (journey.key === "pair") {
        if (row.pairId !== "") add(row.pairId, row.at);
      } else if (step.by === "pair") {
        if (row.pairId === "") continue;
        const list = byPair.get(row.pairId) ?? [];
        list.push(row.at);
        byPair.set(row.pairId, list);
      } else if (row.userId !== "") {
        add(row.userId, row.at);
      }
    }
    // A pair's event counts for each partner from the moment they joined it.
    for (const [userId, pairs] of memberships) {
      for (const { pairId, at: joined } of pairs) {
        for (const at of byPair.get(pairId) ?? []) if (at >= joined) add(userId, at);
      }
    }
    for (const list of units.values()) list.sort((a, b) => a - b);
    return units as ReadonlyMap<string, Occurrences>;
  });
  return byStep;
};

const firstAtOrAfter = (list: Occurrences | undefined, after: number, until: number) =>
  list?.find((at) => at >= after && at <= until);

const unitsOf = (
  journey: Journey,
  rows: ReadonlyArray<JourneyEventRow>,
  from: string | null,
  today: string,
): ReadonlyMap<string, Unit> => {
  const memberships = membershipsOf(rows);
  const byStep = occurrencesOf(journey, rows, memberships);
  const entries = new Map<string, JourneyEventRow>();
  const firstStep = journey.steps[0];
  for (const row of rows) {
    if (firstStep === undefined || !stepMatches(firstStep, row)) continue;
    const day = new Date(row.at).toISOString().slice(0, 10);
    if ((from !== null && day < from) || day > today) continue;
    const unit = journey.key === "pair" ? row.pairId : row.userId;
    if (unit === "") continue;
    const before = entries.get(unit);
    if (before === undefined || row.at < before.at) entries.set(unit, row);
  }
  const window = millisOf(journey.window);
  const units = new Map<string, Unit>();
  for (const [unit, entry] of entries) {
    const start = entry.at;
    const deadline = start + window;
    const reached: Array<number | undefined> = [start];
    let previous = start;
    let stopped = false;
    journey.steps.forEach((step, index) => {
      if (index === 0) return;
      if (step.link === "separate" || stopped) {
        reached.push(undefined);
        return;
      }
      const after = journey.order === "strict" ? previous : start;
      const at = firstAtOrAfter(byStep[index]?.get(unit), after, deadline);
      if (at === undefined) stopped = true;
      else previous = at;
      reached.push(at);
    });
    const pairId =
      journey.key === "pair" ? unit : (memberships.get(unit)?.[0]?.pairId ?? entry.pairId);
    units.set(unit, { entry, reached, deadline, pairId });
  }
  return units;
};

const median = (values: ReadonlyArray<number>): number | null => {
  if (values.length === 0) return null;
  const sorted = values.toSorted((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1
    ? (sorted[middle] ?? null)
    : ((sorted[middle - 1] ?? 0) + (sorted[middle] ?? 0)) / 2;
};

const hidden = (count: number) => count < minimumGroup;

const emptyStep = (step: JourneyStep, linked: boolean): JourneyStepResult => ({
  id: step.id,
  label: step.label,
  linked,
  count: null,
  fromPrevious: null,
  fromFirst: null,
  ratioToPrevious: null,
  medianFromPrevious: null,
  medianFromFirst: null,
});

/** The linked step before `index`, skipping separate ones. */
const previousLinked = (journey: Journey, index: number): number => {
  for (let before = index - 1; before > 0; before--) {
    if (journey.steps[before]?.link !== "separate") return before;
  }
  return 0;
};

const groupOf = (
  journey: Journey,
  value: string | null,
  units: ReadonlyArray<Unit>,
  separateCounts: ReadonlyArray<number>,
  now: number,
): JourneyGroup => {
  const entered = units.length;
  const counts = journey.steps.map((step, index) =>
    step.link === "separate"
      ? (separateCounts[index] ?? 0)
      : units.filter((unit) => unit.reached[index] !== undefined).length,
  );
  const steps = journey.steps.map((step, index): JourneyStepResult => {
    const linked = step.link !== "separate";
    const count = counts[index] ?? 0;
    const before = previousLinked(journey, index);
    const beforeCount = index === 0 ? entered : (counts[before] ?? 0);
    if (hidden(count) || hidden(beforeCount)) return emptyStep(step, linked);
    if (!linked) {
      return { ...emptyStep(step, linked), count, ratioToPrevious: count / beforeCount };
    }
    if (index === 0) return { ...emptyStep(step, linked), count };
    const interval = wilson(count, beforeCount);
    const reached = units.filter((unit) => unit.reached[index] !== undefined);
    const gap = (unit: Unit, from: number) =>
      (unit.reached[index] ?? 0) - (unit.reached[from] ?? 0);
    return {
      ...emptyStep(step, linked),
      count,
      fromPrevious: {
        share: count / beforeCount,
        low: interval?.low ?? 0,
        high: interval?.high ?? 1,
      },
      fromFirst: count / entered,
      medianFromPrevious: median(reached.map((unit) => gap(unit, before))),
      medianFromFirst: median(reached.map((unit) => gap(unit, 0))),
    };
  });
  const stillOpen = units.filter((unit) => unit.deadline > now).length;
  return {
    value,
    entered: hidden(entered) ? null : entered,
    stillOpen: hidden(entered) ? null : stillOpen,
    steps,
  };
};

/** The breakdown's value for a unit: its entry's, or its pair's variant. Undefined leaves the
 * unit out of every group but everyone. */
const valueOf = (
  breakdown: Breakdown,
  unit: Unit,
  variants: ReadonlyMap<string, string>,
): string | undefined => {
  if (typeof breakdown !== "string") return variants.get(unit.pairId);
  const value = fieldOf(unit.entry, breakdown);
  return value === "" ? unknownValue : value;
};

/** A separate step's units, per breakdown value, from its own rows. */
const separateCountsOf = (
  journey: Journey,
  rows: ReadonlyArray<JourneyEventRow>,
  from: string | null,
  today: string,
  valueOfRow: (row: JourneyEventRow) => string | undefined,
) =>
  journey.steps.map((step) => {
    const perValue = new Map<string | null, Set<string>>();
    if (step.link !== "separate") return perValue;
    for (const row of rows) {
      if (!stepMatches(step, row)) continue;
      const day = new Date(row.at).toISOString().slice(0, 10);
      if ((from !== null && day < from) || day > today) continue;
      const unit = journey.key === "pair" ? row.pairId : row.userId;
      if (unit === "") continue;
      for (const key of [null, valueOfRow(row)]) {
        if (key === undefined) continue;
        const set = perValue.get(key) ?? new Set<string>();
        set.add(unit);
        perValue.set(key, set);
      }
    }
    return perValue;
  });

export interface JourneyOptions {
  readonly range?: JourneyRange | undefined;
  readonly breakdown?: Breakdown | undefined;
  /** For which windows are still open. */
  readonly now: number;
}

export const buildJourneyReport = (
  rows: ReadonlyArray<JourneyEventRow>,
  flags: ReadonlyArray<FlagRow>,
  today: string,
  journey: Journey,
  options: JourneyOptions,
): JourneyReport => {
  const range = options.range ?? "90";
  const from = range === "all" ? null : addDays(today, -Number(range) + 1);
  const units = [...unitsOf(journey, rows, from, today).values()];
  const breakdown = options.breakdown;
  const experiment = experimentOf(breakdown);
  const variants = new Map(
    flags
      .filter((flag) => flag.experimentKey === experiment)
      .map((flag) => [flag.pairId, flag.variant]),
  );
  const valueOfRow = (row: JourneyEventRow): string | undefined => {
    if (breakdown === undefined) return undefined;
    if (typeof breakdown !== "string") return variants.get(row.pairId);
    const value = fieldOf(row, breakdown);
    return value === "" ? unknownValue : value;
  };
  const separate = separateCountsOf(journey, rows, from, today, valueOfRow);
  const separateFor = (value: string | null) =>
    separate.map((perValue) => perValue.get(value)?.size ?? 0);

  const groups: Array<JourneyGroup> = [
    groupOf(journey, null, units, separateFor(null), options.now),
  ];
  if (breakdown !== undefined) {
    const byValue = new Map<string, Array<Unit>>();
    for (const unit of units) {
      const value = valueOf(breakdown, unit, variants);
      if (value === undefined) continue;
      const list = byValue.get(value) ?? [];
      list.push(unit);
      byValue.set(value, list);
    }
    const ordered = [...byValue.entries()].toSorted(
      (a, b) => b[1].length - a[1].length || a[0].localeCompare(b[0]),
    );
    const shown = ordered.slice(0, maxGroups - 1);
    const rest = ordered.slice(maxGroups - 1).flatMap(([, list]) => list);
    for (const [value, list] of shown) {
      groups.push(groupOf(journey, value, list, separateFor(value), options.now));
    }
    if (rest.length > 0) {
      const restCounts = journey.steps.map(() => 0);
      groups.push(groupOf(journey, otherGroup, rest, restCounts, options.now));
    }
  }

  return {
    journey,
    today,
    range,
    from,
    breakdown: breakdown === undefined ? null : breakdownName(breakdown),
    groups,
    capped: rows.some((row) => row.capped),
  };
};

/** The journey's breakdown by its name (`app_version`, `experiment:hints`), if it has it. */
export const breakdownByName = (journey: Journey, name: string): Breakdown | undefined =>
  journey.breakdowns.find((breakdown) => breakdownName(breakdown) === name);
