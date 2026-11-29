import type { FlagChange } from "@billet/backend-flags/flag-config";
import { type AppStatus, normalStatus } from "@billet/contracts-http-api/status";
import { Schema } from "effect";
import { diffRows } from "../flags/config-diff.ts";
import type { StatusChange } from "../maintenance/status-api.ts";
import { statusSummary } from "../maintenance/status-summary.ts";
import { type Cell, matchesQuery, type SortDirection, sortRows } from "../ui/sort.ts";

export const AreaFilter = Schema.Literals(["all", "flag", "pair", "maintenance"]);
export type AreaFilter = typeof AreaFilter.Type;
export type Area = Exclude<AreaFilter, "all">;

export const AuditColumn = Schema.Literals(["at", "by", "area", "subject"]);
export type AuditColumn = typeof AuditColumn.Type;

/** One line of the log: a flag change, a pair override, or a saved status. */
export interface AuditRow {
  readonly id: string;
  readonly at: number;
  readonly by: string;
  readonly area: Area;
  /** The flag's key, or `status v<n>`. */
  readonly subject: string;
  readonly action: string;
  readonly pairId: string | null;
  /** The changed fields, or for a status what it changed against the one before. */
  readonly detail: string;
  readonly flagKey: string | null;
}

const flagRow = (change: FlagChange): AuditRow => ({
  id: `flag-${change.id}`,
  at: change.at,
  by: change.by,
  area: change.pairId === undefined ? "flag" : "pair",
  subject: change.key,
  action: change.action,
  pairId: change.pairId ?? null,
  detail: diffRows(change.before, change.after)
    .map((row) => row.path)
    .join(", "),
  flagKey: change.key,
});

/** The first status ever saved is read against the normal one the service starts from. When the
 * one before is past the end of the list, there is nothing to compare, so the whole state shows. */
const previousOf = (changes: ReadonlyArray<StatusChange>, index: number): AppStatus | null => {
  const older = changes[index + 1];
  if (older !== undefined) return older.status;
  return changes[index]?.version === 1 ? normalStatus : null;
};

const statusRow = (change: StatusChange, index: number, all: ReadonlyArray<StatusChange>) => ({
  id: `status-${change.version}`,
  at: change.at,
  by: change.by,
  area: "maintenance" as const,
  subject: `status v${change.version}`,
  action: "save",
  pairId: null,
  detail: statusSummary(change.status, previousOf(all, index)),
  flagKey: null,
});

/** Flag and status changes as one log, newest first. Both lists come newest first. */
export const mergeAudit = (
  flagChanges: ReadonlyArray<FlagChange>,
  statusChanges: ReadonlyArray<StatusChange>,
): ReadonlyArray<AuditRow> =>
  [...flagChanges.map(flagRow), ...statusChanges.map(statusRow)].toSorted((a, b) => b.at - a.at);

const cellOf =
  (column: AuditColumn) =>
  (row: AuditRow): Cell => {
    switch (column) {
      case "at":
        return row.at;
      case "by":
        return row.by;
      case "area":
        return row.area;
      case "subject":
        return row.subject;
    }
  };

export interface AuditView {
  readonly query: string;
  readonly area: AreaFilter;
  readonly column: AuditColumn;
  readonly direction: SortDirection;
}

export const areaMatches = (row: AuditRow, area: AreaFilter) => area === "all" || row.area === area;

export const visibleAudit = (
  rows: ReadonlyArray<AuditRow>,
  view: AuditView,
): ReadonlyArray<AuditRow> =>
  sortRows(
    rows.filter(
      (row) =>
        areaMatches(row, view.area) &&
        matchesQuery(
          `${row.by} ${row.subject} ${row.action} ${row.area} ${row.pairId ?? ""}`,
          view.query,
        ),
    ),
    cellOf(view.column),
    view.direction,
  );
