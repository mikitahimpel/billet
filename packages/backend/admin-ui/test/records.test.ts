import { describe, expect, it } from "vitest";
import {
  cell,
  momentCell,
  nextSort,
  type RecordRow,
  text,
  visibleRecords,
} from "../src/ui/records.ts";

const row = (key: string, amount: number | null, tags: ReadonlyArray<string> = []): RecordRow => ({
  key,
  search: `${key} owner`,
  tags,
  cells: [cell(key, text(key)), amount === null ? cell(null) : cell(amount, text(String(amount)))],
});

const rows = [row("b", 2, ["refunded"]), row("a", null), row("c", 9, ["refunded", "flagged"])];
const view = { query: "", filter: "all", column: null, direction: "ascending" } as const;

describe("visibleRecords", () => {
  it("keeps the server's order when no column is chosen", () => {
    expect(visibleRecords(rows, view).map((r) => r.key)).toEqual(["b", "a", "c"]);
  });

  it("sorts by a column with empty cells last both ways", () => {
    const down = visibleRecords(rows, { ...view, column: 1, direction: "descending" });
    expect(down.map((r) => r.key)).toEqual(["c", "b", "a"]);
    const up = visibleRecords(rows, { ...view, column: 1, direction: "ascending" });
    expect(up.map((r) => r.key)).toEqual(["b", "c", "a"]);
  });

  it("filters by tag and searches every word", () => {
    expect(visibleRecords(rows, { ...view, filter: "flagged" }).map((r) => r.key)).toEqual(["c"]);
    expect(visibleRecords(rows, { ...view, query: "OWNER b" }).map((r) => r.key)).toEqual(["b"]);
    expect(visibleRecords(rows, { ...view, query: "nobody" })).toHaveLength(0);
  });
});

describe("nextSort", () => {
  it("starts numbers and moments biggest first, text A first, and flips on a second click", () => {
    expect(nextSort({ column: 0, direction: "ascending" }, 1, true)).toEqual({
      column: 1,
      direction: "descending",
    });
    expect(nextSort({ column: 1, direction: "descending" }, 0, false).direction).toBe("ascending");
    expect(nextSort({ column: 1, direction: "descending" }, 1, true).direction).toBe("ascending");
  });
});

describe("momentCell", () => {
  it("shows never or a dash for a missing moment, and sorts it last", () => {
    expect(momentCell(null, "relative")).toEqual(cell(null, text("never")));
    expect(momentCell(null, "exact")).toEqual(cell(null, text("—")));
  });
});
