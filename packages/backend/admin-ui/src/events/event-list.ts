import { Schema } from "effect";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type { AppEvent } from "@billet/contracts-admin-api/panel";

export const SourceFilter = Schema.Literals(["all", "app", "server"]);
export type SourceFilter = typeof SourceFilter.Type;

export const EventColumn = Schema.Literals([
  "name",
  "source",
  "total",
  "change",
  "pairs7d",
  "people",
  "lastDay",
  "firstDay",
]);
export type EventColumn = typeof EventColumn.Type;

/** Columns of counts start from the largest on their first click, the rest from A. */
export const NUMERIC_COLUMNS: ReadonlySet<EventColumn> = new Set([
  "total",
  "change",
  "pairs7d",
  "people",
]);

/** The ratio to the span before; empty, so it sorts last, when there was nothing before. */
export const changeRatio = (event: AppEvent): number | null =>
  event.previousTotal === 0 ? null : event.total / event.previousTotal;

const cellOf =
  (column: EventColumn) =>
  (event: AppEvent): Cell => {
    switch (column) {
      case "name":
        return event.name;
      case "source":
        return event.source;
      case "total":
        return event.total;
      case "change":
        return changeRatio(event);
      case "pairs7d":
        return event.pairs7d;
      case "people":
        return event.people;
      case "lastDay":
        return event.lastDay;
      case "firstDay":
        return event.firstDay;
    }
  };

export interface EventListView {
  readonly query: string;
  readonly source: SourceFilter;
  readonly column: EventColumn;
  readonly direction: SortDirection;
}

/** The events the toolbar lets through, in the order of the sorted column. */
export const visibleEvents = (
  events: ReadonlyArray<AppEvent>,
  view: EventListView,
): ReadonlyArray<AppEvent> =>
  sortRows(
    events.filter(
      (event) =>
        (view.source === "all" || event.source === view.source) &&
        matchesQuery(`${event.name} ${event.label} ${event.source}`, view.query),
    ),
    cellOf(view.column),
    view.direction,
  );

/** A click on the sorted column flips it; a new column starts from its natural end. */
export const nextSort = (
  view: Pick<EventListView, "column" | "direction">,
  column: EventColumn,
): Pick<EventListView, "column" | "direction"> => {
  if (view.column === column) {
    return { column, direction: view.direction === "ascending" ? "descending" : "ascending" };
  }
  return { column, direction: NUMERIC_COLUMNS.has(column) ? "descending" : "ascending" };
};
