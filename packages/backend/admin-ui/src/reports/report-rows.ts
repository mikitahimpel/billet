import { pairCell } from "../pairs/pair-cell.ts";
import { cell, monoCell, momentCell, pill, type RecordRow, textCell } from "../ui/records.ts";
import type { Report } from "@billet/contracts-admin-api/panel";

export const reportRow = (r: Report): RecordRow => ({
  key: r.id,
  search: `${r.reason} ${r.reportedId} ${r.pairId} ${r.details ?? ""}`,
  tags: [],
  cells: [
    cell(r.reason, pill(r.reason, "warn")),
    monoCell(r.reportedId),
    pairCell(r.pairId),
    monoCell(r.noteId),
    textCell(r.details),
    momentCell(r.createdAt, "relative"),
  ],
});

/** Reports about a particular note or photo, rather than the person in general. */
export const onANote = (reports: ReadonlyArray<Report>): number =>
  reports.filter((r) => r.noteId !== null).length;
