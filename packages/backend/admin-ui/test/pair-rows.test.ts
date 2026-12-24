import type { ExperimentKey } from "@billet/contracts-domain/flags";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { describe, expect, it } from "vitest";
import {
  pairFlagRows,
  reasonText,
  sortedEvents,
  startingPick,
  visiblePairFlags,
} from "../src/pairs/pair-rows.ts";
import type { PairDetail as Pair } from "@billet/contracts-admin-api/pairs";
import { flagItem } from "./fixtures.ts";

const pair: Pair = {
  pairId: "p-1" as PairId,
  pairHash: "abc",
  members: 2,
  pairedAt: 1_000,
  assignments: [{ key: "retired", variant: "b", assignedAt: 1_000 }],
  overrides: [
    { key: "home-layout", variant: "immersive", setAt: 2_000, setBy: "owner@example.com" },
  ],
  decisions: [
    { key: "home-layout", variant: "immersive", reason: "override" },
    { key: "hints", reason: "draft" },
  ],
  events: [
    { name: "NoteSent", count: 3 },
    { name: "AppOpened", count: 9 },
  ],
};

describe("pairFlagRows", () => {
  const rows = pairFlagRows(pair, [flagItem(), flagItem({ key: "hints" as ExperimentKey })]);

  it("lists every key the flags, decisions, assignments or overrides name", () => {
    expect(rows.map((row) => row.key).toSorted()).toEqual(["hints", "home-layout", "retired"]);
    expect(rows.find((row) => row.key === "retired")?.flag).toBeUndefined();
  });

  it("starts the picker on the override, else the default", () => {
    const home = rows.find((row) => row.key === "home-layout");
    const hints = rows.find((row) => row.key === "hints");
    expect(home === undefined ? "" : startingPick(home)).toBe("immersive");
    expect(hints === undefined ? "" : startingPick(hints)).toBe("classic");
  });

  it("sorts by what the pair gets now, unlisted last, and searches keys", () => {
    const view = { query: "", column: "now", direction: "ascending" } as const;
    expect(visiblePairFlags(rows, view).map((row) => row.key)[0]).toBe("home-layout");
    expect(visiblePairFlags(rows, { ...view, query: "hin" }).map((row) => row.key)).toEqual([
      "hints",
    ]);
  });
});

describe("reasonText", () => {
  it("says the known reasons in words and passes unknown ones through", () => {
    expect(reasonText("outside-exposure")).toBe("Outside the exposure percentage");
    expect(reasonText("new-reason")).toBe("new-reason");
  });
});

describe("sortedEvents", () => {
  it("sorts by count or by name", () => {
    expect(sortedEvents(pair.events, "count", "descending").map((e) => e.name)).toEqual([
      "AppOpened",
      "NoteSent",
    ]);
    expect(sortedEvents(pair.events, "name", "descending").map((e) => e.name)).toEqual([
      "NoteSent",
      "AppOpened",
    ]);
  });
});
