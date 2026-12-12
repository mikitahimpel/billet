import { describe, expect, it } from "vitest";
import {
  effectiveSplit,
  formatTrend,
  splitOf,
  splitValue,
  toneOf,
  trendReadout,
  trendSeries,
} from "../src/trends/trend-view.ts";
import type { TrendGroup, Trends } from "@billet/contracts-admin-api/trends";
import { trendQuery } from "../src/trends/trends-api.ts";

const groupOf = (group: string, values: ReadonlyArray<number | null>): TrendGroup => ({
  group,
  total: 10,
  previousTotal: 8,
  points: values.map((value, index) => ({
    start: `2026-11-0${index + 2}`,
    value,
    previous: index === 0 ? null : 4,
    source: index === 0 ? "d1" : "analytics-engine",
  })),
});

const answerOf = (groups: ReadonlyArray<TrendGroup>, interval: "day" | "week" = "day") =>
  ({
    today: "2026-11-29",
    query: { event: "AppOpened", metric: "count", interval, range: "90", split: "none" },
    from: "2026-09-01",
    previousFrom: "2026-06-03",
    engine: "used",
    groups,
    experiments: [],
  }) satisfies Trends;

describe("formatTrend", () => {
  it("writes counts whole, per pair with two decimals, and a hidden point as too few", () => {
    expect(formatTrend(1234, "count")).toBe("1,234");
    expect(formatTrend(1.3, "perPair")).toBe("1.30");
    expect(formatTrend(null, "people")).toBe("too few");
  });
});

describe("the split select", () => {
  it("round-trips a plain split and a variant split", () => {
    expect(splitOf("os")).toEqual({ split: "os", key: undefined });
    expect(splitOf("variant:home-layout")).toEqual({ split: "variant", key: "home-layout" });
    expect(splitValue("variant", "home-layout")).toBe("variant:home-layout");
    expect(splitOf("nonsense")).toEqual({ split: "none", key: undefined });
  });

  it("asks for no split when a variant split names no experiment", () => {
    expect(effectiveSplit("variant", undefined)).toBe("none");
    expect(effectiveSplit("variant", "home-layout")).toBe("variant");
  });
});

describe("toneOf", () => {
  it("gives one line the accent, colours a split by sorted name, and other grey", () => {
    expect(toneOf([groupOf("all", [])])("all")).toBe("s1");
    const tone = toneOf([groupOf("1.2", []), groupOf("1.0", []), groupOf("other", [])]);
    expect(tone("1.0")).toBe("c1");
    expect(tone("1.2")).toBe("c2");
    expect(tone("other")).toBe("other");
  });
});

describe("trendSeries", () => {
  it("adds the period before only behind a lone line", () => {
    expect(trendSeries(answerOf([groupOf("all", [1, 2])])).map((s) => s.name)).toEqual([
      "Count",
      "Period before",
    ]);
    expect(trendSeries(answerOf([groupOf("a", [1]), groupOf("b", [2])]))).toHaveLength(2);
  });
});

describe("trendReadout", () => {
  it("reads a point with the period before and its source", () => {
    expect(trendReadout(answerOf([groupOf("all", [5, 7])]), 1)).toBe(
      "Nov 3: 7 (period before: 4) · from Analytics Engine",
    );
    expect(trendReadout(answerOf([groupOf("a", [5]), groupOf("b", [null])], "week"), 0)).toBe(
      "Week of Nov 2: a 5 · b too few",
    );
  });
});

describe("trendQuery", () => {
  it("sends the key only with a split by variant", () => {
    const base = { event: "AppOpened", metric: "count", interval: "day", range: "90" } as const;
    expect(trendQuery({ ...base, split: "os", key: "home-layout" }).key).toBeUndefined();
    expect(trendQuery({ ...base, split: "variant", key: "home-layout" }).key).toBe("home-layout");
  });
});
