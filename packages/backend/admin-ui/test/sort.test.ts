import { describe, expect, it } from "vitest";
import { compareCells, matchesQuery, sortRows } from "../src/ui/sort.ts";

describe("sortRows", () => {
  it("orders numbers by size and text with numbers inside it in order", () => {
    expect(sortRows([10, 9, 100], (n) => n, "ascending")).toEqual([9, 10, 100]);
    expect(sortRows(["v10", "v9"], (s) => s, "ascending")).toEqual(["v9", "v10"]);
  });

  it("keeps empty cells last in both directions", () => {
    const rows = [{ at: null }, { at: 2 }, { at: 1 }];
    expect(sortRows(rows, (row) => row.at, "ascending").map((row) => row.at)).toEqual([1, 2, null]);
    expect(sortRows(rows, (row) => row.at, "descending").map((row) => row.at)).toEqual([
      2,
      1,
      null,
    ]);
  });

  it("is stable for equal cells", () => {
    const rows = [
      { id: "a", n: 1 },
      { id: "b", n: 1 },
    ];
    expect(sortRows(rows, (row) => row.n, "descending").map((row) => row.id)).toEqual(["a", "b"]);
  });

  it("compares text without case", () => {
    expect(compareCells("Alpha", "alpha")).toBe(0);
  });
});

describe("matchesQuery", () => {
  it("needs every word, in any case and order", () => {
    expect(matchesQuery("home-layout flag owner@example.com", "OWNER home")).toBe(true);
    expect(matchesQuery("home-layout flag", "home lighting")).toBe(false);
    expect(matchesQuery("anything", "  ")).toBe(true);
  });
});
