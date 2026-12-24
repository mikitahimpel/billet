import { Schema } from "effect";
import type { FlagItem } from "@billet/contracts-admin-api/experiments";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type { PairDetail as Pair } from "@billet/contracts-admin-api/pairs";

/** Why the pair gets what it gets, in the owner's words. */
const REASONS: Readonly<Record<string, string>> = {
  killed: "Killed, so everyone gets the default",
  override: "An admin override is set",
  draft: "Still a draft, not started",
  stored: "Kept from its stored assignment",
  "stored-retired": "Stored variant was retired",
  stopped: "Stopped, no new assignments",
  "not-targeted": "Outside the targeting rules",
  entered: "Newly entered the experiment",
  "outside-exposure": "Outside the exposure percentage",
};

/** A reason the panel doesn't know yet reads as the server wrote it. */
export const reasonText = (reason: string): string => REASONS[reason] ?? reason;

type Decision = Pair["decisions"][number];
type Assignment = Pair["assignments"][number];
type Override = Pair["overrides"][number];

/** One flag as this pair sees it. `flag` is missing for a key no longer in the flag list. */
export interface PairFlagRow {
  readonly key: string;
  readonly decision: Decision | undefined;
  readonly assignment: Assignment | undefined;
  readonly override: Override | undefined;
  readonly flag: FlagItem | undefined;
}

/** Every key the flag list, the decisions, the stored assignments or the overrides name. */
export const pairFlagRows = (
  pair: Pair,
  flags: ReadonlyArray<FlagItem>,
): ReadonlyArray<PairFlagRow> => {
  const byKey = new Map<string, FlagItem>(flags.map((flag) => [flag.key, flag]));
  const decisions = new Map(pair.decisions.map((decision) => [decision.key, decision]));
  const assignments = new Map(pair.assignments.map((assignment) => [assignment.key, assignment]));
  const overrides = new Map(pair.overrides.map((override) => [override.key, override]));
  const keys = new Set([
    ...byKey.keys(),
    ...decisions.keys(),
    ...assignments.keys(),
    ...overrides.keys(),
  ]);
  return [...keys].map((key) => ({
    key,
    decision: decisions.get(key),
    assignment: assignments.get(key),
    override: overrides.get(key),
    flag: byKey.get(key),
  }));
};

/** The variant the row's picker starts on: the override if set, else the flag's default. */
export const startingPick = (row: PairFlagRow): string =>
  row.override?.variant ?? row.flag?.config.default ?? "";

export const PairColumn = Schema.Literals(["key", "now", "stored", "override"]);
export type PairColumn = typeof PairColumn.Type;

const cellOf =
  (column: PairColumn) =>
  (row: PairFlagRow): Cell => {
    switch (column) {
      case "key":
        return row.key;
      case "now":
        return row.decision?.variant ?? null;
      case "stored":
        return row.assignment?.variant ?? null;
      case "override":
        return row.override?.variant ?? null;
    }
  };

export const visiblePairFlags = (
  rows: ReadonlyArray<PairFlagRow>,
  view: { readonly query: string; readonly column: PairColumn; readonly direction: SortDirection },
): ReadonlyArray<PairFlagRow> =>
  sortRows(
    rows.filter((row) => matchesQuery(row.key, view.query)),
    cellOf(view.column),
    view.direction,
  );

export const EventColumn = Schema.Literals(["name", "count"]);
export type EventColumn = typeof EventColumn.Type;

export const sortedEvents = (
  events: Pair["events"],
  column: EventColumn,
  direction: SortDirection,
): Pair["events"] =>
  sortRows(events, (event) => (column === "name" ? event.name : event.count), direction);
