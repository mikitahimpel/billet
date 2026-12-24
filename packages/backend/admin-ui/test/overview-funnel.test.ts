import type { OverviewFunnelStep } from "@billet/contracts-admin-api/analytics";
import { describe, expect, it } from "vitest";
import { funnelRates, funnelRows, funnelStarted } from "../src/overview/overview-funnel.ts";

const steps: ReadonlyArray<OverviewFunnelStep> = [
  { step: "install", label: "Installed", count: null, note: "App Store Connect" },
  { step: "signedIn", label: "Signed in", count: 200 },
  { step: "paired", label: "Paired", count: 150 },
  { step: "firstNote", label: "First note", count: 0 },
  { step: "secondDay", label: "Second day", count: 0 },
];

describe("the overview funnel", () => {
  it("gives a step without a count no rate and compares the next with the last count", () => {
    expect(funnelRates(steps).map((step) => step.fromPrevious)).toEqual([
      null,
      null,
      0.75,
      0,
      null,
    ]);
  });

  it("draws each bar against the largest step, with the rate and the note under the label", () => {
    const rows = funnelRows(steps);
    expect(rows[0]).toEqual({
      label: "Installed",
      share: null,
      value: "—",
      note: "App Store Connect",
    });
    expect(rows[2]).toEqual({
      label: "Paired",
      share: 0.75,
      value: "150",
      note: "75% from step before",
    });
  });

  it("has not started while nobody signed in", () => {
    expect(funnelStarted(steps.map((step) => ({ ...step, count: step.count && 0 })))).toBe(false);
    expect(funnelStarted(steps)).toBe(true);
  });
});
