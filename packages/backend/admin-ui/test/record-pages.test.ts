import { describe, expect, it } from "vitest";
import { onboardingSummary, pickBars, stepRow } from "../src/onboarding/onboarding-rows.ts";
import type { OnboardingStats, OnboardingStepStats } from "@billet/contracts-admin-api/operations";
import {
  ownerCell,
  packName,
  purchaseRow,
  purchaseSummary,
} from "../src/purchases/purchase-rows.ts";
import type { PurchaseRow } from "@billet/contracts-admin-api/operations";
import { onANote, reportRow } from "../src/reports/report-rows.ts";
import { checkDays, liveCode } from "../src/review/review-rows.ts";

const purchase = (overrides: Partial<PurchaseRow> = {}): PurchaseRow => ({
  originalTransactionId: "2000001",
  transactionId: "2000001",
  ownerId: "pair-1",
  productId: "com.mikitahimpel.billet.coins.small",
  coins: 100,
  environment: "Production",
  status: "credited",
  refunds: 0,
  flagged: false,
  purchasedAt: 1_000,
  createdAt: 1_000,
  updatedAt: 2_000,
  ...overrides,
});

describe("purchases", () => {
  it("counts refunded and flagged purchases", () => {
    const summary = purchaseSummary([
      purchase(),
      purchase({ status: "refunded" }),
      purchase({ status: "refunded", flagged: true }),
    ]);
    expect(summary).toEqual({ count: 3, refunded: 2, flagged: 1 });
  });

  it("names the pack, links a pair and never a demo wallet", () => {
    expect(packName("com.mikitahimpel.billet.coins.large")).toBe("coins.large");
    expect(ownerCell("pair-1").parts[0]).toMatchObject({
      _tag: "Link",
      href: "/admin/pairs/pair-1",
    });
    expect(ownerCell("demo:ABC").parts[0]).toMatchObject({ _tag: "Text", text: "demo:ABC" });
  });

  it("tags a flagged refund for both filters", () => {
    expect(purchaseRow(purchase({ status: "refunded", flagged: true })).tags).toEqual([
      "refunded",
      "flagged",
    ]);
  });
});

describe("reports", () => {
  const report = {
    id: "r1",
    reporterId: "user-1",
    reportedId: "user-2",
    pairId: "pair-1",
    reason: "spam",
    details: null,
    noteId: null,
    createdAt: 5,
  };

  it("shows a dash for missing details and note, and counts reports on a note", () => {
    const cells = reportRow(report).cells;
    expect(cells[3]?.parts).toHaveLength(0);
    expect(cells[4]?.parts).toHaveLength(0);
    expect(onANote([report, { ...report, id: "r2", noteId: "n1" }])).toBe(1);
  });
});

describe("review", () => {
  it("takes 1 to 30 whole days and nothing else", () => {
    expect(checkDays(" 7 ")).toEqual({ _tag: "Valid", days: 7 });
    expect(checkDays("30")._tag).toBe("Valid");
    for (const bad of ["", "0", "31", "2.5", "seven"]) expect(checkDays(bad)._tag).toBe("Invalid");
  });

  it("finds the live code", () => {
    const code = {
      lastFour: "ABCD",
      createdAt: 1,
      createdBy: "a",
      expiresAt: 2,
      revokedAt: null,
      claims: 0,
      lastClaimedAt: null,
    };
    expect(liveCode([{ ...code, live: false }])).toBeUndefined();
    expect(
      liveCode([
        { ...code, live: false },
        { ...code, lastFour: "LIVE", live: true },
      ])?.lastFour,
    ).toBe("LIVE");
  });
});

const step = (overrides: Partial<OnboardingStepStats> = {}): OnboardingStepStats => ({
  id: "distance",
  kind: "Single",
  title: "Do you live together?",
  native: false,
  answered: 10,
  skipped: 0,
  skipRate: 0,
  options: [
    { id: "a", label: "Together", count: 8 },
    { id: "b", label: "Apart", count: 2 },
  ],
  values: [],
  ...overrides,
});

describe("onboarding", () => {
  it("has no skip rate before anyone reached a step", () => {
    const empty: OnboardingStats = {
      version: "v",
      accounts: 0,
      steps: [step({ answered: 0, skipped: 0, skipRate: null })],
      retired: [],
    };
    expect(onboardingSummary(empty).skipRate).toBeNull();
    expect(stepRow(empty.steps[0] as OnboardingStepStats).cells[5]?.parts).toHaveLength(0);
  });

  it("scales bars to the most picked and reads shares over the step's answers", () => {
    const bars = pickBars(step());
    expect(bars.map((bar) => bar.share)).toEqual([1, 0.25]);
    expect(bars[1]?.note).toBe("20% of answers");
  });

  it("draws a range step by its values", () => {
    const bars = pickBars(step({ kind: "Range", options: [], values: [{ value: 3, count: 4 }] }));
    expect(bars).toMatchObject([{ label: "3", value: "4" }]);
  });
});
