import { Schema } from "effect";
import { type Cell, matchesQuery, SortDirection, sortRows } from "./sort.ts";

/* A table described as data, for the record pages (Purchases, Reports, App Review, Onboarding):
   each cell says what it shows and the value it sorts by, so one component draws them all. */

export const RecordTone = Schema.Literals(["neutral", "good", "bad", "warn", "info"]);

/** One piece of a cell. `Moment` reads as "3 days ago" (`relative`) or a date (`exact`). */
export const RecordPart = Schema.Union([
  Schema.TaggedStruct("Text", { text: Schema.String, mono: Schema.Boolean }),
  Schema.TaggedStruct("Link", { text: Schema.String, href: Schema.String, mono: Schema.Boolean }),
  Schema.TaggedStruct("Pill", { text: Schema.String, tone: RecordTone, outline: Schema.Boolean }),
  Schema.TaggedStruct("Moment", {
    at: Schema.Number,
    style: Schema.Literals(["relative", "exact"]),
  }),
]);
export type RecordPart = typeof RecordPart.Type;

export const RecordCell = Schema.Struct({
  sort: Schema.NullOr(Schema.Union([Schema.String, Schema.Number])),
  parts: Schema.Array(RecordPart),
});
export type RecordCell = typeof RecordCell.Type;

/** `tags` are the filter values the row matches besides "all"; `search` is the text the search
 * box looks through. */
export const RecordRow = Schema.Struct({
  key: Schema.String,
  cells: Schema.Array(RecordCell),
  search: Schema.String,
  tags: Schema.Array(Schema.String),
});
export type RecordRow = typeof RecordRow.Type;

export const RecordColumn = Schema.Struct({
  label: Schema.String,
  numeric: Schema.Boolean,
  optional: Schema.Boolean,
});
export type RecordColumn = typeof RecordColumn.Type;

/** The filter that keeps every row. */
export const ALL = "all";

export const text = (value: string): RecordPart => ({ _tag: "Text", text: value, mono: false });
export const mono = (value: string): RecordPart => ({ _tag: "Text", text: value, mono: true });
export const link = (value: string, href: string): RecordPart => ({
  _tag: "Link",
  text: value,
  href,
  mono: true,
});
export const pill = (
  value: string,
  tone: typeof RecordTone.Type = "neutral",
  outline = tone === "neutral",
): RecordPart => ({ _tag: "Pill", text: value, tone, outline });

/** A cell that sorts by `sort`; with no parts it shows "—". */
export const cell = (sort: Cell, ...parts: ReadonlyArray<RecordPart>): RecordCell => ({
  sort,
  parts,
});
export const textCell = (value: string | null): RecordCell =>
  value === null || value === "" ? cell(null) : cell(value, text(value));
export const monoCell = (value: string | null): RecordCell =>
  value === null || value === "" ? cell(null) : cell(value, mono(value));
export const numberCell = (value: number): RecordCell =>
  cell(value, text(value.toLocaleString("en-US")));
export const momentCell = (at: number | null, style: "relative" | "exact"): RecordCell =>
  at === null
    ? cell(null, text(style === "relative" ? "never" : "—"))
    : cell(at, { _tag: "Moment", at, style });

export const column = (
  label: string,
  options: { readonly numeric?: boolean; readonly optional?: boolean } = {},
): RecordColumn => ({
  label,
  numeric: options.numeric === true,
  optional: options.optional === true,
});

export interface RecordView {
  readonly query: string;
  readonly filter: string;
  /** `null` keeps the order the rows came in. */
  readonly column: number | null;
  readonly direction: SortDirection;
}

export const filterMatches = (row: RecordRow, filter: string): boolean =>
  filter === ALL || row.tags.includes(filter);

/** The rows the filter and the search keep, sorted by the chosen column. */
export const visibleRecords = (
  rows: ReadonlyArray<RecordRow>,
  view: RecordView,
): ReadonlyArray<RecordRow> => {
  const kept = rows.filter(
    (row) => filterMatches(row, view.filter) && matchesQuery(row.search, view.query),
  );
  const index = view.column;
  if (index === null) return kept;
  return sortRows(kept, (row) => row.cells[index]?.sort ?? null, view.direction);
};

/** The first click on a column sorts text up and numbers and moments down: the biggest or newest
 * first. A second click on the same column flips it. */
export const nextSort = (
  view: Pick<RecordView, "column" | "direction">,
  clicked: number,
  descendingFirst: boolean,
): Pick<RecordView, "column" | "direction"> => {
  if (view.column === clicked) {
    return {
      column: clicked,
      direction: view.direction === "ascending" ? "descending" : "ascending",
    };
  }
  return { column: clicked, direction: descendingFirst ? "descending" : "ascending" };
};
