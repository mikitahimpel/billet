import { describe, expect, it } from "vitest";
import type { FeatureUsage, Overview, RetentionGrid } from "@billet/contracts-admin-api/analytics";
import { reportRows, toCsv, type UsageRetention } from "../src/report.ts";

const stat = (current: number | null, previous: number | null) => ({
  current,
  previous,
  series: [],
});
const share = (count: number, of: number) => ({
  count,
  of,
  share: count / of,
  interval: { low: 0.1, high: 0.9 },
});

const overview: Overview = {
  today: "2026-12-13",
  range: {
    days: 7,
    from: "2026-12-07",
    to: "2026-12-13",
    previousFrom: "2026-11-30",
    previousTo: "2026-12-06",
  },
  stats: {
    installs: stat(10, 8),
    dau: stat(4, null),
    wau: stat(6, 5),
    newPairs: stat(2, 1),
    notesPerPairPerDay: stat(1.5, 1),
    pairCompletion: { current: share(1, 2), previous: { count: 0, of: 0 } },
    d1: { current: share(1, 4), previous: share(2, 4) },
    d7: { current: share(1, 4), previous: share(1, 4) },
  },
  totals: { users: 40, pairs: 18, notes: 900 },
  daily: [{ day: "2026-12-13", dau: 4, wau: 6, pairsCreated: 1, notes: 12, installs: 2 }],
  funnel: [],
  pairCompletion: share(1, 2),
  notesPerPairPerDay: { pairs: 2, mean: 1.5 },
  retention: [],
};

const retention: RetentionGrid = {
  today: "2026-12-13",
  days: [1, 7],
  filter: { variant: null, appVersion: null },
  rows: [
    {
      week: "all",
      pairs: 12,
      cells: {
        both: [
          { state: "value", count: 6, of: 12, share: 0.5, low: 0.25, high: 0.75, partial: false },
          { state: "pending" },
        ],
        either: [],
        bothNote: [],
      },
    },
  ],
  options: { variants: [], appVersions: [] },
};

const features: FeatureUsage = {
  today: "2026-12-13",
  from: { d7: "2026-12-07", d30: "2026-11-14" },
  split: "home-layout",
  groups: [
    { variant: "a", active: { d7: 10, d30: 20 } },
    { variant: "b, new", active: { d7: 3, d30: 4 } },
  ],
  areas: [{ area: "notes", label: "Notes" }],
  rows: [
    {
      area: "notes",
      event: "NoteSent",
      cells: [
        { d7: { count: 5, of: 10, share: 0.5, low: 0.2, high: 0.8 }, d30: null },
        { d7: null, d30: null },
      ],
    },
  ],
  experiments: ["home-layout"],
};

const report: UsageRetention = { days: "7", overview, retention, features };

describe("report usage-retention", () => {
  const rows = reportRows(report);

  it("puts both periods of each overview stat side by side, a share with its bounds", () => {
    expect(rows.filter((row) => row.section === "overview" && row.metric === "installs")).toEqual([
      {
        section: "overview",
        metric: "installs",
        group: "",
        period: "2026-12-07..2026-12-13",
        value: 10,
      },
      {
        section: "overview",
        metric: "installs",
        group: "",
        period: "2026-11-30..2026-12-06",
        value: 8,
      },
    ]);
    expect(rows.find((row) => row.metric === "pairCompletion")).toMatchObject({
      value: 0.5,
      count: 1,
      of: 2,
      low: 0.1,
      high: 0.9,
    });
    expect(rows.filter((row) => row.metric === "pairCompletion")[1]?.value).toBeNull();
  });

  it("gives each retention cell its cohort and day, and no share while pending", () => {
    expect(rows.filter((row) => row.section === "retention")).toEqual([
      {
        section: "retention",
        metric: "both",
        group: "all",
        period: "d1",
        value: 0.5,
        count: 6,
        of: 12,
        low: 0.25,
        high: 0.75,
      },
      { section: "retention", metric: "both", group: "all", period: "d7", value: null },
    ]);
  });

  it("writes CSV with a header, quoting what needs it and leaving gaps empty", () => {
    const lines = toCsv(reportRows(report)).split("\n");
    expect(lines[0]).toBe("section,metric,group,period,value,count,of,low,high");
    expect(lines).toContain("features,notes/NoteSent,a,d7,0.5,5,10,0.2,0.8");
    expect(lines).toContain('features,notes/NoteSent,"b, new",d30,,,,,');
    expect(lines).toContain("daily,notes,,2026-12-13,12,,,,");
  });
});
