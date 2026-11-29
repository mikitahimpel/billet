import type { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { describe, expect, it } from "vitest";
import { servingText, splitShares, stateOf, visibleFlags } from "../src/flags/flag-list.ts";
import { config, flagItem } from "./fixtures.ts";

const view = { query: "", kind: "all", column: "key", direction: "ascending" } as const;

describe("stateOf", () => {
  it("lets killed beat the status", () => {
    expect(stateOf({ ...config, killed: true })).toEqual({ tone: "bad", text: "killed" });
    expect(stateOf(config)).toEqual({ tone: "good", text: "running" });
    expect(stateOf({ ...config, status: "draft" })).toEqual({ tone: "muted", text: "draft" });
  });
});

describe("servingText", () => {
  it("names the split only while it runs with weight on several variants", () => {
    expect(servingText(config)).toBe("classic 50% · immersive 50%");
    expect(servingText({ ...config, status: "stopped" })).toBe("classic");
    expect(servingText({ ...config, killed: true })).toBe("classic");
  });

  it("names the one variant with weight", () => {
    const weights = { ...config.weights, ["classic" as VariantId]: 0 };
    expect(servingText({ ...config, weights })).toBe("immersive");
  });
});

describe("splitShares", () => {
  it("gives every variant 0 when all weights are 0", () => {
    expect(splitShares({ a: 0, b: 0 })).toEqual({ a: 0, b: 0 });
    expect(splitShares({ a: 1, b: 3 })).toEqual({ a: 0.25, b: 0.75 });
  });
});

describe("visibleFlags", () => {
  const items = [
    flagItem(),
    flagItem({ key: "hints" as ExperimentKey, kind: "experiment", version: 0, updatedAt: null }),
    flagItem({ key: "room-lighting" as ExperimentKey, version: 9 }),
  ];

  it("filters by kind and by the words of the query", () => {
    expect(visibleFlags(items, { ...view, kind: "experiment" }).map((i) => i.key)).toEqual([
      "hints",
    ]);
    expect(visibleFlags(items, { ...view, query: "room" }).map((i) => i.key)).toEqual([
      "room-lighting",
    ]);
  });

  it("sorts by the chosen column, never-edited last", () => {
    const byVersion = visibleFlags(items, { ...view, column: "changed", direction: "descending" });
    expect(byVersion.map((i) => i.key).at(-1)).toBe("hints");
    expect(
      visibleFlags(items, { ...view, column: "version", direction: "descending" }).map(
        (i) => i.key,
      ),
    ).toEqual(["room-lighting", "home-layout", "hints"]);
  });
});
