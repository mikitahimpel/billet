import { normalStatus } from "@billet/contracts-http-api/status";
import { Schema } from "effect";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";
import type { StatusChange } from "@billet/contracts-admin-api/operations";
import { statusSummary } from "./status-summary.ts";

export interface StatusRow {
  readonly version: number;
  readonly at: number;
  readonly by: string;
  readonly summary: string;
}

/** Each save read against the one before it; the first ever against the normal status, and the
 * oldest one shown, whose predecessor is past the list, as its whole state. */
export const statusRows = (changes: ReadonlyArray<StatusChange>): ReadonlyArray<StatusRow> =>
  changes.map((change, index) => {
    const older = changes[index + 1];
    const previous =
      older !== undefined ? older.status : change.version === 1 ? normalStatus : null;
    return {
      version: change.version,
      at: change.at,
      by: change.by,
      summary: statusSummary(change.status, previous),
    };
  });

export const StatusColumn = Schema.Literals(["at", "version", "by"]);
export type StatusColumn = typeof StatusColumn.Type;

export const visibleStatusRows = (
  rows: ReadonlyArray<StatusRow>,
  view: {
    readonly query: string;
    readonly column: StatusColumn;
    readonly direction: SortDirection;
  },
): ReadonlyArray<StatusRow> =>
  sortRows(
    rows.filter((row) => matchesQuery(`${row.by} ${row.summary}`, view.query)),
    (row): Cell => (view.column === "by" ? row.by : view.column === "at" ? row.at : row.version),
    view.direction,
  );
