import { describe, expect, it } from "vitest";
import { heatLevel, niceTicks, pathOf, pointsOf, readoutOf } from "../src/ui/chart.ts";

describe("niceTicks", () => {
  it("steps by 1, 2, 2.5 or 5 times a power of ten up past the highest value", () => {
    expect(niceTicks(420)).toEqual([0, 200, 400, 600]);
    expect(niceTicks(1_430)).toEqual([0, 500, 1000, 1500]);
    expect(niceTicks(0.74)).toEqual([0, 0.2, 0.4, 0.6, 0.8]);
  });

  it("is a single zero for an empty or all-zero series", () => {
    expect(niceTicks(0)).toEqual([0]);
  });
});

describe("heatLevel", () => {
  it("runs from h0 to h6 against the view's highest share", () => {
    expect(heatLevel(0, 0.8)).toBe("h0");
    expect(heatLevel(0.4, 0.8)).toBe("h3");
    expect(heatLevel(0.8, 0.8)).toBe("h6");
  });

  it("is the faintest step when nothing is above zero", () => {
    expect(heatLevel(0, 0)).toBe("h0");
  });
});

describe("pointsOf and pathOf", () => {
  it("spreads values over the width with the top of the range at the top", () => {
    const points = pointsOf(
      [0, 5, 10],
      { left: 0, top: 0, width: 100, height: 50 },
      { min: 0, max: 10 },
    );
    expect(points).toEqual([
      { x: 0, y: 50 },
      { x: 50, y: 25 },
      { x: 100, y: 0 },
    ]);
    expect(pathOf(points)).toBe("M0 50 L50 25 L100 0");
  });
});

describe("readoutOf", () => {
  it("names the hovered day and every series' value on it", () => {
    const chart = {
      xLabels: ["Nov 1", "Nov 2"],
      series: [
        { name: "Active", tone: "s1" as const, values: [10, 12] },
        { name: "Before", tone: "s2" as const, values: [9, 11] },
      ],
    };
    expect(readoutOf(chart, 1)).toBe("Nov 2 · Active 12 · Before 11");
    expect(readoutOf(chart, null)).toBeNull();
  });
});
