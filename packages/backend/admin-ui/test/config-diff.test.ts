import type { VariantId } from "@billet/contracts-domain/flags";
import { describe, expect, it } from "vitest";
import { diffConfig, showValue } from "../src/flags/config-diff.ts";
import { config } from "./fixtures.ts";

describe("diffConfig", () => {
  it("lists every changed leaf by its dotted path", () => {
    const after = {
      ...config,
      exposure: 50,
      weights: { ...config.weights, ["immersive" as VariantId]: 0 },
      targeting: { pairIds: ["p1"] },
    };
    expect(diffConfig(config, after)).toEqual([
      { path: "weights.immersive", before: 50, after: 0 },
      { path: "exposure", before: 100, after: 50 },
      { path: "targeting.pairIds", before: undefined, after: ["p1"] },
    ]);
  });

  it("finds nothing in an unchanged config, and reads a history's null as empty", () => {
    expect(diffConfig(config, { ...config })).toEqual([]);
    expect(diffConfig(null, { exposure: 1 })).toEqual([
      { path: "exposure", before: undefined, after: 1 },
    ]);
  });

  it("shows text as it is, lists as their items and objects as key: value", () => {
    expect(showValue("classic")).toBe("classic");
    expect(showValue(["a", "b"])).toBe("a, b");
    expect(showValue([])).toBe("none");
    expect(showValue([{ id: "classic", weight: 1 }])).toBe("id: classic, weight: 1");
    expect(showValue(0.5)).toBe("0.5");
    expect(showValue(undefined)).toBe("—");
  });
});
