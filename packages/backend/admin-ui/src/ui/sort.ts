import { Schema } from "effect";

export const SortDirection = Schema.Literals(["ascending", "descending"]);
export type SortDirection = typeof SortDirection.Type;

export type Cell = string | number | null;

/** Numbers by size, text by locale with numbers inside it in order, empty values always last. */
export const compareCells = (a: Cell, b: Cell): number => {
  const emptyA = a === null || a === "";
  const emptyB = b === null || b === "";
  if (emptyA || emptyB) return Number(emptyA) - Number(emptyB);
  if (typeof a === "number" && typeof b === "number") return a - b;
  return String(a).localeCompare(String(b), "en", { numeric: true, sensitivity: "base" });
};

/** A stable sort on one column; empty cells stay last in both directions. */
export const sortRows = <Row>(
  rows: ReadonlyArray<Row>,
  cellOf: (row: Row) => Cell,
  direction: SortDirection,
): ReadonlyArray<Row> => {
  const sign = direction === "ascending" ? 1 : -1;
  return rows
    .map((row, index) => ({ row, index, cell: cellOf(row) }))
    .sort((left, right) => {
      const leftEmpty = left.cell === null || left.cell === "";
      const rightEmpty = right.cell === null || right.cell === "";
      if (leftEmpty || rightEmpty) return Number(leftEmpty) - Number(rightEmpty);
      return sign * compareCells(left.cell, right.cell) || left.index - right.index;
    })
    .map(({ row }) => row);
};

/** Every word of the query appears somewhere in the row's text, in any case. */
export const matchesQuery = (text: string, query: string): boolean => {
  const haystack = text.toLowerCase();
  return query
    .toLowerCase()
    .split(/\s+/)
    .filter((word) => word !== "")
    .every((word) => haystack.includes(word));
};
