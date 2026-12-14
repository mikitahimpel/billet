import { describe, expect, it } from "vitest";
import { buildTrends } from "../src/admin-trends.ts";
import type { BuildEventRow } from "../src/admin-retention.ts";
import { type TrendQuery } from "@billet/contracts-admin-api/trends";

const today = "2026-11-04";

/** `n` pairs who each opened the app once on `day`, on `appVersion`. */
const opens = (
  n: number,
  day: string,
  appVersion = "1.2.0+14",
  prefix = "p",
): Array<BuildEventRow> =>
  Array.from({ length: n }, (_, i) => ({
    pairId: `${prefix}${i}`,
    userId: `${prefix}${i}-a`,
    name: "AppOpened" as const,
    day,
    count: 2,
    firstAt: Date.parse(`${day}T09:00:00Z`),
    appVersion,
    os: "iOS 26.1",
  }));

const base: TrendQuery = {
  event: "AppOpened",
  metric: "count",
  interval: "day",
  range: "30",
  split: "none",
};

describe("buildTrends", () => {
  it("counts per day, hides a day under 5 pairs, and lines up the period before", () => {
    const events = [
      ...opens(6, "2026-11-04"),
      ...opens(3, "2026-11-03"),
      ...opens(5, "2026-10-05"),
    ];
    const trends = buildTrends(events, [], today, base);
    expect(trends.from).toBe("2026-10-06");
    expect(trends.previousFrom).toBe("2026-09-06");
    const points = trends.groups[0]?.points ?? [];
    expect(points).toHaveLength(30);
    expect(points.at(-1)).toMatchObject({ start: today, value: 12, previous: 10 });
    expect(points.at(-2)?.value).toBeNull();
    expect(trends.groups[0]).toMatchObject({ group: "all", total: 18, previousTotal: 10 });
  });

  it("measures people, pairs and count per pair", () => {
    const events = opens(5, "2026-11-04");
    const value = (metric: TrendQuery["metric"]) =>
      buildTrends(events, [], today, { ...base, metric }).groups[0]?.points.at(-1)?.value;
    expect([value("count"), value("people"), value("pairs"), value("perPair")]).toEqual([
      10, 5, 5, 2,
    ]);
  });

  it("gives a server-recorded row the person's build from that day", () => {
    const events: Array<BuildEventRow> = [
      ...opens(5, "2026-11-04", "1.3.0+17"),
      ...Array.from({ length: 5 }, (_, i) => ({
        pairId: `p${i}`,
        userId: `p${i}-a`,
        name: "NoteSent" as const,
        day: "2026-11-04",
        count: 1,
        firstAt: 0,
        appVersion: null,
      })),
    ];
    const trends = buildTrends(events, [], today, { ...base, event: "NoteSent", split: "version" });
    expect(trends.groups.map(({ group }) => group)).toEqual(["1.3.0+17"]);
  });

  it("keeps the eight biggest groups and adds up the rest as other", () => {
    const events = Array.from({ length: 10 }, (_, v) =>
      opens(5 + v, "2026-11-04", `1.${v}.0+${v}`, `v${v}-`),
    ).flat();
    const trends = buildTrends(events, [], today, { ...base, split: "version" });
    expect(trends.groups).toHaveLength(9);
    expect(trends.groups[0]?.group).toBe("1.9.0+9");
    expect(trends.groups.at(-1)).toMatchObject({ group: "other", total: (5 + 6) * 2 });
  });
});
