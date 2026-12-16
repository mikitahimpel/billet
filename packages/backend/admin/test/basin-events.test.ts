import { describe, expect, it } from "vitest";
import {
  type BasinPersonRow,
  basinPageSize,
  detailRowsOf,
  detailRowsSql,
  personRowsOf,
  personRowsSql,
} from "../src/basin-events.ts";

const row = (overrides: Partial<BasinPersonRow>): BasinPersonRow => ({
  pair_ref: "abc",
  analytics_id: "person-1",
  name: "NoteSent",
  day: "2026-12-01",
  app_version: "",
  os: "",
  count: 1,
  first_at: 1_000,
  last_at: 1_000,
  ...overrides,
});

describe("personRowsSql", () => {
  it("counts each id once and keeps only legacy rows on the days the copy covers", () => {
    const sql = personRowsSql("");
    expect(sql).toContain("QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY ts) = 1");
    expect(sql).toContain("source = 'legacy'");
    expect(sql).toContain("day > (SELECT COALESCE(MAX(day), '') FROM analytics.events");
    expect(sql).toContain("WHERE analytics_id IS NOT NULL");
  });

  it("pages by key, with the largest limit Basin SQL takes", () => {
    const sql = personRowsSql("2026-12-01|abc");
    expect(sql).toContain("WHERE k > '2026-12-01|abc' ORDER BY k");
    expect(sql).toContain(`LIMIT ${basinPageSize}`);
  });

  it("quotes the key so it can't end the string", () => {
    expect(personRowsSql("it's")).toContain("k > 'it''s'");
    expect(detailRowsSql("it's")).toContain("k > 'it''s'");
  });
});

describe("detailRowsSql", () => {
  it("sums counts and values of rows with a detail", () => {
    const sql = detailRowsSql("");
    expect(sql).toContain("SUM(COALESCE(value, 0)) AS total");
    expect(sql).toContain("WHERE detail IS NOT NULL");
  });
});

describe("personRowsOf", () => {
  it("merges a day's builds into one row with the latest build and system", () => {
    const rows = personRowsOf(
      [
        row({ app_version: "1.0+1", os: "iOS 26.0", count: 2, first_at: 100, last_at: 200 }),
        row({ app_version: "1.1+3", os: "iOS 26.1", count: "3", first_at: "300", last_at: "400" }),
        row({ app_version: "", os: "", count: 1, first_at: 50, last_at: 50 }),
      ],
      (ref) => `pair-of-${ref}`,
    );
    expect(rows).toEqual([
      {
        pairId: "pair-of-abc",
        userId: "person-1",
        name: "NoteSent",
        day: "2026-12-01",
        count: 6,
        firstAt: 50,
        lastAt: 400,
        appVersion: "1.1+3",
        os: "iOS 26.1",
      },
    ]);
  });

  it("keeps an empty pair empty, and other people and days apart", () => {
    const rows = personRowsOf(
      [row({ pair_ref: "", day: "2026-12-02" }), row({ analytics_id: "person-2" }), row({})],
      () => "never",
    );
    expect(rows.map(({ pairId, userId, day }) => [pairId, userId, day])).toEqual([
      ["never", "person-2", "2026-12-01"],
      ["never", "person-1", "2026-12-01"],
      ["", "person-1", "2026-12-02"],
    ]);
  });
});

describe("detailRowsOf", () => {
  it("reads int64 strings as numbers, oldest day first", () => {
    expect(
      detailRowsOf([
        { name: "ShopItemBought", detail: "hat", day: "2026-12-02", count: "2", total: "40" },
        { name: "CatChosen", detail: "tabby", day: "2026-12-01", count: 1, total: 0 },
      ]),
    ).toEqual([
      { name: "CatChosen", detail: "tabby", day: "2026-12-01", count: 1, total: 0 },
      { name: "ShopItemBought", detail: "hat", day: "2026-12-02", count: 2, total: 40 },
    ]);
  });
});
