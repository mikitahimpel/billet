import { describe, expect, it } from "vitest";
import {
  countDelta,
  dayLabel,
  formatDuration,
  formatShare,
  shareDelta,
  tileDelta,
} from "../src/ui/format.ts";

describe("dayLabel", () => {
  it("reads a UTC day as month and date", () => {
    expect(dayLabel("2026-11-03")).toBe("Nov 3");
  });
});

describe("formatShare", () => {
  it("drops a trailing .0 and shows a dash for nothing", () => {
    expect(formatShare(0.5)).toBe("50%");
    expect(formatShare(0.4251)).toBe("42.5%");
    expect(formatShare(undefined)).toBe("—");
  });
});

describe("formatDuration", () => {
  it.each([
    [null, "—"],
    [20_000, "under 1 min"],
    [45 * 60_000, "45 min"],
    [3 * 3_600_000 + 5 * 60_000, "3 h 5 min"],
    [2 * 86_400_000, "2 d"],
    [2 * 86_400_000 + 4 * 3_600_000, "2 d 4 h"],
  ])("reads %s as %s", (ms, text) => {
    expect(formatDuration(ms)).toBe(text);
  });
});

describe("countDelta", () => {
  it("is a percent change with one decimal under 10%", () => {
    expect(countDelta(105, 100)).toEqual({ direction: "up", text: "+5%" });
    expect(countDelta(90.5, 100)).toEqual({ direction: "down", text: "−9.5%" });
    expect(countDelta(250, 100)).toEqual({ direction: "up", text: "+150%" });
  });

  it("says why there is nothing to compare", () => {
    expect(countDelta(5, null)).toEqual({ direction: "none", text: "no earlier data" });
    expect(countDelta(5, 0)).toEqual({ direction: "none", text: "new this period" });
    expect(countDelta(0, 0)).toEqual({ direction: "flat", text: "no change" });
  });
});

describe("shareDelta", () => {
  it("is a change in points, flat under a twentieth of a point", () => {
    expect(shareDelta(0.4, 0.35)).toEqual({ direction: "up", text: "+5 pts" });
    expect(shareDelta(0.3, 0.3004)).toEqual({ direction: "flat", text: "no change" });
    expect(shareDelta(undefined, 0.3).direction).toBe("none");
  });
});

describe("tileDelta", () => {
  it("shows nothing when there is nothing to compare", () => {
    expect(tileDelta({ direction: "none", text: "no earlier data" })).toBeUndefined();
    expect(tileDelta({ direction: "up", text: "+5%" })).toEqual({ direction: "up", text: "+5%" });
  });
});
