import { describe, expect, it } from "vitest";
import {
  addStep,
  DEFAULT_STEPS,
  enteredText,
  funnelRows,
  groupTitle,
  removeStep,
  replaceStep,
  stepsOf,
} from "../src/funnels/funnel-builder.ts";
import { funnelQuery, type FunnelGroup } from "../src/funnels/funnels-api.ts";

const group: FunnelGroup = {
  variant: null,
  entered: 40,
  steps: [
    { name: "PairClaimed", count: 40, fromPrevious: null, fromFirst: 1, medianFromPrevious: null },
    {
      name: "NoteSent",
      count: 30,
      fromPrevious: { share: 0.75, low: 0.6, high: 0.86 },
      fromFirst: 0.75,
      medianFromPrevious: 45 * 60_000,
    },
    {
      name: "WidgetAdded",
      count: null,
      fromPrevious: null,
      fromFirst: null,
      medianFromPrevious: null,
    },
  ],
};

describe("stepsOf", () => {
  it("opens with the default funnel and passes the URL's steps to the server as they are", () => {
    expect(stepsOf(undefined)).toEqual(DEFAULT_STEPS);
    expect(stepsOf("A,B,,C")).toEqual(["A", "B", "C"]);
  });
});

describe("editing steps", () => {
  it("keeps 2 to 6 steps and adds the first name not used yet", () => {
    expect(replaceStep(["A", "B"], 1, "C")).toEqual(["A", "C"]);
    expect(removeStep(["A", "B"], 0)).toEqual(["A", "B"]);
    expect(removeStep(["A", "B", "C"], 0)).toEqual(["B", "C"]);
    expect(addStep(["A", "B"], ["A", "B", "C", "D"])).toEqual(["A", "B", "C"]);
    expect(addStep(["A", "B", "C", "D", "E", "F"], ["G"])).toHaveLength(6);
    expect(addStep(["A", "B"], ["A", "B"])).toEqual(["A", "B"]);
  });
});

describe("funnelRows", () => {
  it("reads each step as the old panel did, with too few where a count is hidden", () => {
    const [first, second, third] = funnelRows(group);
    expect(first).toMatchObject({ label: "1. PairClaimed", bar: 1, conversion: "—", median: "—" });
    expect(second).toMatchObject({
      bar: 0.75,
      count: "30",
      conversion: "75%",
      conversionTitle: "95% interval 60%–86%; 75% of step 1",
      median: "45 min",
    });
    expect(third).toMatchObject({ bar: null, count: "too few", conversion: "too few" });
  });
});

describe("group lines", () => {
  it("names the whole group Everyone and counts step 1 in the unit picked", () => {
    expect(groupTitle(group)).toBe("Everyone");
    expect(enteredText(group, "person")).toBe("40 people did step 1");
    expect(enteredText({ ...group, entered: null }, "pair")).toBe("Under 5 pairs: too few");
  });
});

describe("funnelQuery", () => {
  it("adds the split only when there is one", () => {
    const args = { steps: ["A", "B"], window: "7d", unit: "pair", range: "90" };
    expect(funnelQuery(args)).toBe("steps=A%2CB&window=7d&unit=pair&range=90");
    expect(funnelQuery({ ...args, split: "home-layout" })).toContain("&split=home-layout");
  });
});
