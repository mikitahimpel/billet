import { describe, expect, it } from "vitest";
import { countDelta, shareDelta, tileDelta } from "../src/ui/delta.ts";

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
