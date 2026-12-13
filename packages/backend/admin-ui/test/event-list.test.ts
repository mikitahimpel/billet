import { describe, expect, it } from "vitest";
import { nextSort, visibleEvents } from "../src/events/event-list.ts";
import type { AppEvent } from "@billet/contracts-admin-api/panel";

const event = (name: string, source: "app" | "server", total: number, previous: number) =>
  ({
    name,
    label: `${name} in words`,
    source,
    total,
    previousTotal: previous,
    daily: [],
    pairs7d: 0,
    people: 0,
    firstDay: total > 0 ? "2026-11-01" : null,
    lastDay: total > 0 ? "2026-11-20" : null,
  }) satisfies AppEvent;

const events = [
  event("AppOpened", "app", 50, 25),
  event("NoteSent", "server", 80, 0),
  event("CatPetted", "app", 10, 20),
  event("TipShown", "app", 0, 0),
];

describe("the event list", () => {
  it("filters by source and search words", () => {
    const view = { query: "", source: "app", column: "total", direction: "descending" } as const;
    expect(visibleEvents(events, view).map((e) => e.name)).toEqual([
      "AppOpened",
      "CatPetted",
      "TipShown",
    ]);
    expect(visibleEvents(events, { ...view, source: "all", query: "server" })).toHaveLength(1);
    expect(
      visibleEvents(events, { ...view, query: "CatPetted in words" }).map((e) => e.name),
    ).toEqual(["CatPetted"]);
  });

  it("sorts by change, with no earlier data last either way", () => {
    const view = { query: "", source: "all", column: "change", direction: "descending" } as const;
    expect(visibleEvents(events, view).map((e) => e.name)).toEqual([
      "AppOpened",
      "CatPetted",
      "NoteSent",
      "TipShown",
    ]);
  });

  it("starts a count column from the largest and a text column from A", () => {
    const view = { column: "total", direction: "descending" } as const;
    expect(nextSort(view, "people")).toEqual({ column: "people", direction: "descending" });
    expect(nextSort(view, "name")).toEqual({ column: "name", direction: "ascending" });
    expect(nextSort(view, "total")).toEqual({ column: "total", direction: "ascending" });
  });
});
