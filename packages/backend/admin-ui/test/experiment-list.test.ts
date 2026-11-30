import type { ExperimentKey } from "@billet/contracts-domain/flags";
import { describe, expect, it } from "vitest";
import {
  actionsOf,
  forestAxis,
  formatMetricDiff,
  verdictLines,
  verdictSummary,
  visibleExperiments,
} from "../src/experiments/experiment-list.ts";
import type { ExperimentItem, Results } from "../src/experiments/experiments-api.ts";
import { config, flagItem } from "./fixtures.ts";

const results = (overrides: Partial<Results> = {}): Results => ({
  variants: [
    {
      variant: "classic",
      pairs: 12,
      northStar: { of: 10, count: 4, share: 0.4, interval: { low: 0.2, high: 0.6 } },
      medianToFirstNote: null,
    },
  ],
  caution: "",
  verdict: { kind: "no-data", leader: null, small: true, text: "Not enough data yet: few." },
  baseline: "classic",
  metrics: [],
  warnings: [],
  ...overrides,
});

const experiment = (overrides: Partial<ExperimentItem> = {}): ExperimentItem => ({
  ...flagItem({ kind: "experiment" }),
  results: null,
  ...overrides,
});

describe("actionsOf", () => {
  it("offers start or stop by status, then kill or unkill", () => {
    expect(actionsOf({ ...config, status: "draft" })).toEqual(["start", "kill"]);
    expect(actionsOf({ ...config, status: "stopped", killed: true })).toEqual(["start", "unkill"]);
    expect(actionsOf(config)).toEqual(["stop", "kill"]);
  });
});

describe("verdictSummary", () => {
  it("reads ahead, no difference, and not enough data", () => {
    expect(verdictSummary(null)).toEqual({ _tag: "NoPairs" });
    const ahead = results({
      verdict: { kind: "ahead", leader: "immersive", small: false, text: "" },
    });
    expect(verdictSummary(ahead)).toEqual({ _tag: "Ahead", leader: "immersive" });
    const overlap = results({ verdict: { kind: "overlap", leader: null, small: false, text: "" } });
    expect(verdictSummary(overlap)).toEqual({ _tag: "NoDifference" });
    const small = results({ verdict: { kind: "overlap", leader: null, small: true, text: "" } });
    expect(verdictSummary(small)).toEqual({ _tag: "NotEnough" });
  });
});

describe("verdictLines", () => {
  it("splits the sentence at its colon and capitalises the rest", () => {
    expect(verdictLines(results().verdict)).toEqual({
      title: "Not enough data yet",
      body: "Few.",
    });
  });
});

describe("formatMetricDiff", () => {
  it("writes points for a share and two places for a rate", () => {
    expect(formatMetricDiff("share", 0.021)).toBe("+2.1 pts");
    expect(formatMetricDiff("perDay", -0.4)).toBe("−0.40");
    expect(formatMetricDiff("perDay", 0)).toBe("±0.00");
  });
});

describe("forestAxis", () => {
  it("steps by tenths up to 40% and by fifths above", () => {
    expect(forestAxis(0.33)).toEqual({ top: 0.4, ticks: [0, 0.1, 0.2, 0.3, 0.4] });
    expect(forestAxis(0.71)).toEqual({ top: 0.8, ticks: [0, 0.2, 0.4, 0.6, 0.8] });
    expect(forestAxis(0).top).toBe(0.1);
  });
});

describe("visibleExperiments", () => {
  const items = [
    experiment({ key: "rooms" as ExperimentKey, results: results() }),
    experiment({ key: "story" as ExperimentKey, config: { ...config, status: "draft" } }),
    experiment({ key: "hints" as ExperimentKey, config: { ...config, killed: true } }),
  ];
  const view = { query: "", status: "all", column: "key", direction: "ascending" } as const;

  it("filters by status, killed beating running", () => {
    expect(visibleExperiments(items, { ...view, status: "killed" }).map((i) => i.key)).toEqual([
      "hints",
    ]);
    expect(visibleExperiments(items, { ...view, status: "running" }).map((i) => i.key)).toEqual([
      "rooms",
    ]);
  });

  it("sorts by pairs, largest first", () => {
    const sorted = visibleExperiments(items, { ...view, column: "pairs", direction: "descending" });
    expect(sorted[0]?.key).toBe("rooms");
  });
});
