import { describe, expect, it } from "vitest";
import { dropNulls } from "../src/ui/admin-http.ts";
import { clip, dayLabel, formatDuration, formatInterval, formatPercent } from "../src/ui/format.ts";

describe("format", () => {
  it("writes shares and intervals as the old panel did", () => {
    expect(formatPercent(0.425)).toBe("42.5%");
    expect(formatPercent(0.4)).toBe("40%");
    expect(formatPercent(null)).toBe("—");
    expect(formatInterval({ low: 0.312, high: 0.48 })).toBe("31%–48%");
    expect(formatInterval(null)).toBe("no interval yet");
  });

  it("writes durations in the largest two units", () => {
    expect(formatDuration(20_000)).toBe("under 1 min");
    expect(formatDuration(70 * 60_000)).toBe("1 h 10 min");
    expect(formatDuration(27 * 3_600_000)).toBe("1 d 3 h");
    expect(formatDuration(null)).toBe("—");
  });

  it("reads a UTC day as month and date", () => {
    expect(dayLabel("2026-11-03")).toBe("Nov 3");
  });

  it("clips long text with an ellipsis", () => {
    expect(clip("abcdef", 4)).toBe("abc…");
    expect(clip("abc", 4)).toBe("abc");
  });
});

describe("dropNulls", () => {
  it("removes null fields at any depth, keeping nulls in arrays", () => {
    expect(dropNulls({ a: null, b: { c: null, d: 1 }, e: [null, { f: null }] })).toEqual({
      b: { d: 1 },
      e: [null, {}],
    });
  });
});
