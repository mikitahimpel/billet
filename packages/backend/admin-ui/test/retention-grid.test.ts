import { describe, expect, it } from "vitest";
import { retentionQuery, type RetentionRow } from "../src/retention/retention-api.ts";
import { cellView, highestShare, weekLabel } from "../src/retention/retention-grid.ts";

const value = (share: number, partial = false) =>
  ({ state: "value", count: 3, of: 10, share, low: 0.1, high: 0.6, partial }) as const;

const row = (week: string, both: RetentionRow["cells"]["both"]): RetentionRow => ({
  week,
  pairs: 10,
  cells: { both, either: [], bothNote: [] },
});

describe("highestShare", () => {
  it("is the top share of the mode shown, ignoring hidden cells", () => {
    const rows = [
      row("2026-11-02", [value(0.3), { state: "too-few" }]),
      row("2026-11-09", [value(0.5), { state: "pending" }]),
    ];
    expect(highestShare(rows, "both")).toBe(0.5);
    expect(highestShare(rows, "either")).toBe(0);
  });
});

describe("cellView", () => {
  it("shows a share with its count and interval, italic while pairs are young", () => {
    expect(cellView(value(0.3, true), 0.5)).toEqual({
      text: "30%",
      classes: [expect.stringMatching(/^h\d$/), "partial"],
      title: "3 of 10 pairs · 95% interval 10%–60% · some pairs of this week are still too young",
    });
  });

  it("shows no number for too few pairs or a day not reached", () => {
    expect(cellView({ state: "too-few" }, 0.5).text).toBe("too few");
    expect(cellView({ state: "pending" }, 0.5)).toMatchObject({ text: "", classes: ["unreached"] });
  });
});

describe("weekLabel", () => {
  it("names a week by its Monday and the total row by name", () => {
    expect(weekLabel("2026-11-02")).toBe("Nov 2 week");
    expect(weekLabel("all")).toBe("All weeks");
  });
});

describe("retentionQuery", () => {
  it("leaves an absent filter out", () => {
    expect(retentionQuery({ variant: undefined, version: undefined })).toBe("");
    expect(retentionQuery({ variant: "home-layout=classic", version: "1.2" })).toBe(
      "?variant=home-layout%3Dclassic&version=1.2",
    );
  });
});
