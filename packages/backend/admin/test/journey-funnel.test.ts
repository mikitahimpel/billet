import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { Journey } from "@billet/contracts-journeys/journey";
import { buildJourneyReport, journeyEventNamesOf } from "../src/journey-funnel.ts";
import type { JourneyEventRow } from "../src/journey-sql.ts";

const today = "2026-12-30";
const hour = 3_600_000;
const day = 24 * hour;
/** Noon on the day before `today`, UTC. */
const start = Date.parse("2026-12-29T12:00:00Z") - 10 * day;
const now = Date.parse(`${today}T12:00:00Z`);

const row = (name: string, userId: string, at: number, extra: Partial<JourneyEventRow> = {}) => ({
  at,
  name,
  detail: "",
  userId,
  pairId: "",
  appVersion: "1.2.0+1",
  os: "iOS 26.1",
  platform: "ios" as const,
  capped: false,
  ...extra,
});

const journeyOf = (json: Record<string, unknown>) =>
  Schema.decodeUnknownSync(Journey)({
    id: "test",
    version: 1,
    title: "Test",
    key: "account",
    order: "strict",
    window: "7d",
    breakdowns: [],
    ...json,
  });

const people = (count: number, prefix = "p") =>
  Array.from({ length: count }, (_, index) => `${prefix}${index}`);

const counts = (report: ReturnType<typeof buildJourneyReport>, group = 0) =>
  report.groups[group]?.steps.map(({ count }) => count);

describe("buildJourneyReport", () => {
  const twoSteps = journeyOf({
    steps: [
      { id: "open", label: "Open", events: ["AppOpened"] },
      { id: "note", label: "Note", events: ["NoteSent"] },
    ],
  });

  it("counts a later step only at or after the one before, in strict order", () => {
    const rows = [
      ...people(6).map((id) => row("AppOpened", id, start)),
      ...people(5).map((id) => row("NoteSent", id, start + hour)),
      // Before the step 1: not counted in strict order.
      row("NoteSent", "p5", start - hour),
    ];
    const report = buildJourneyReport(rows, [], today, twoSteps, { range: "30", now });
    expect(counts(report)).toEqual([6, 5]);
    expect(report.groups[0]?.steps[1]?.medianFromPrevious).toBe(hour);
    expect(report.groups[0]?.steps[1]?.fromPrevious?.share).toBeCloseTo(5 / 6);
  });

  it("counts any order inside the window, and nothing after it closes", () => {
    const anyOrder = journeyOf({ ...twoSteps, order: "any", steps: twoSteps.steps });
    const rows = [
      ...people(6).map((id) => row("AppOpened", id, start)),
      ...people(5).map((id) => row("NoteSent", id, start + 2 * hour)),
      // After the 7-day window.
      row("NoteSent", "p5", start + 8 * day),
    ];
    expect(counts(buildJourneyReport(rows, [], today, anyOrder, { range: "30", now }))).toEqual([
      6, 5,
    ]);
  });

  it("enters each unit at its first step 1 in the range", () => {
    const rows = [
      ...people(5).map((id) => row("AppOpened", id, start - 40 * day)),
      ...people(5).map((id) => row("NoteSent", id, start - 40 * day + hour)),
    ];
    expect(buildJourneyReport(rows, [], today, twoSteps, { range: "30", now }).groups[0]).toEqual(
      expect.objectContaining({ entered: null }),
    );
    expect(counts(buildJourneyReport(rows, [], today, twoSteps, { range: "all", now }))).toEqual([
      5, 5,
    ]);
  });

  it("matches a step's filter on the detail", () => {
    const filtered = journeyOf({
      steps: [
        {
          id: "age",
          label: "Age",
          events: ["OnboardingStepViewed"],
          where: [{ field: "detail", is: "age" }],
        },
        { id: "note", label: "Note", events: ["NoteSent"] },
      ],
    });
    const rows = [
      ...people(6).map((id) => row("OnboardingStepViewed", id, start, { detail: "age" })),
      ...people(6, "q").map((id) => row("OnboardingStepViewed", id, start, { detail: "name" })),
    ];
    expect(counts(buildJourneyReport(rows, [], today, filtered, { range: "30", now }))).toEqual([
      6,
      null,
    ]);
  });

  it("counts a step by the pair for each partner, from when they joined", () => {
    const byPair = journeyOf({
      steps: [
        { id: "open", label: "Open", events: ["AppOpened"] },
        { id: "paired", label: "Paired", events: ["PairClaimed"] },
        { id: "game", label: "Game", events: ["GameStarted"], by: "pair" },
      ],
    });
    const rows = people(6).flatMap((id, index) => {
      const pairId = `pair${Math.floor(index / 2)}`;
      // Only the first partner of each pair starts the game.
      const game = index % 2 === 0 ? [row("GameStarted", id, start + 3 * hour, { pairId })] : [];
      return [
        row("AppOpened", id, start),
        row("PairClaimed", id, start + hour, { pairId }),
        ...game,
      ];
    });
    expect(journeyEventNamesOf(byPair)).toContain("PairClaimed");
    expect(counts(buildJourneyReport(rows, [], today, byPair, { range: "30", now }))).toEqual([
      6, 6, 6,
    ]);
  });

  it("counts a separate step apart, as a ratio and not a conversion", () => {
    const separate = journeyOf({
      steps: [
        { id: "open", label: "Open", events: ["AppOpened"] },
        { id: "widget", label: "Widget", events: ["WidgetAdded"], link: "separate" },
      ],
    });
    const rows = [
      ...people(10).map((id) => row("AppOpened", id, start)),
      ...people(5, "w").map((id) => row("WidgetAdded", id, start)),
    ];
    const step = buildJourneyReport(rows, [], today, separate, { range: "30", now }).groups[0]
      ?.steps[1];
    expect(step).toMatchObject({ linked: false, count: 5, fromPrevious: null });
    expect(step?.ratioToPrevious).toBeCloseTo(0.5);
  });

  it("breaks down by the entry's build and by an experiment's variant", () => {
    const withBreakdowns = journeyOf({
      key: "pair",
      steps: [
        { id: "paired", label: "Paired", events: ["PairClaimed"] },
        { id: "note", label: "Note", events: ["NoteSent"] },
      ],
      breakdowns: ["app_version", { experiment: "hints" }],
    });
    const rows = people(12).flatMap((id, index) => {
      const pairId = `pair${index}`;
      const appVersion = index < 6 ? "1.1.0+1" : "1.2.0+1";
      return [
        row("PairClaimed", id, start, { pairId, appVersion }),
        row("NoteSent", id, start + hour, { pairId }),
      ];
    });
    const flags = people(12).map((_, index) => ({
      pairId: `pair${index}`,
      experimentKey: "hints",
      variant: index % 2 === 0 ? "on" : "holdout",
    }));
    const byBuild = buildJourneyReport(rows, flags, today, withBreakdowns, {
      range: "30",
      breakdown: "app_version",
      now,
    });
    expect(byBuild.groups.map(({ value, entered }) => [value, entered])).toEqual([
      [null, 12],
      ["1.1.0+1", 6],
      ["1.2.0+1", 6],
    ]);
    const byVariant = buildJourneyReport(rows, flags, today, withBreakdowns, {
      range: "30",
      breakdown: { experiment: "hints" },
      now,
    });
    expect(byVariant.groups.map(({ value }) => value)).toEqual([null, "holdout", "on"]);
    expect(byVariant.breakdown).toBe("experiment:hints");
  });

  it("says how many windows are still open", () => {
    const rows = people(6).map((id) => row("AppOpened", id, now - day));
    expect(
      buildJourneyReport(rows, [], today, twoSteps, { range: "7", now }).groups[0]?.stillOpen,
    ).toBe(6);
  });
});
