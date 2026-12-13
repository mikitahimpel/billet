import { Console, Effect } from "effect";
import { Command, Flag } from "effect/cli";
import type {
  FeatureUsage,
  Overview,
  RetentionCell,
  RetentionGrid,
} from "@billet/contracts-admin-api/analytics";
import { DayRange } from "@billet/contracts-admin-api/analytics";
import type { BoundedShare, Share } from "@billet/contracts-admin-api/share";
import { AdminConnection } from "./connection.ts";
import { asUserError } from "./failures.ts";

export interface UsageRetention {
  readonly days: DayRange;
  readonly overview: Overview;
  readonly retention: RetentionGrid;
  readonly features: FeatureUsage;
}

/**
 * One measurement per line, so a spreadsheet can filter and pivot it. `value` is the number itself
 * or the share; `count`, `of`, `low` and `high` are filled for shares.
 */
export interface ReportRow {
  readonly section: string;
  readonly metric: string;
  readonly group: string;
  readonly period: string;
  readonly value: number | null;
  readonly count?: number | undefined;
  readonly of?: number | undefined;
  readonly low?: number | undefined;
  readonly high?: number | undefined;
}

export const reportColumns = [
  "section",
  "metric",
  "group",
  "period",
  "value",
  "count",
  "of",
  "low",
  "high",
] as const satisfies ReadonlyArray<keyof ReportRow>;

const shareRow = (base: Omit<ReportRow, "value">, share: Share): ReportRow => ({
  ...base,
  value: share.share ?? null,
  count: share.count,
  of: share.of,
  low: share.interval?.low,
  high: share.interval?.high,
});

const boundedRow = (base: Omit<ReportRow, "value">, share: BoundedShare | null): ReportRow =>
  share === null
    ? { ...base, value: null }
    : {
        ...base,
        value: share.share,
        count: share.count,
        of: share.of,
        low: share.low,
        high: share.high,
      };

const overviewRows = (overview: Overview): ReadonlyArray<ReportRow> => {
  const section = "overview";
  const group = "";
  const { stats } = overview;
  const numbers = {
    installs: stats.installs,
    dau: stats.dau,
    wau: stats.wau,
    newPairs: stats.newPairs,
    notesPerPairPerDay: stats.notesPerPairPerDay,
  };
  const shares = { pairCompletion: stats.pairCompletion, d1: stats.d1, d7: stats.d7 };
  const range = overview.range;
  const current = `${range.from}..${range.to}`;
  const previous = `${range.previousFrom}..${range.previousTo}`;
  return [
    ...Object.entries(numbers).flatMap(([metric, stat]) => [
      { section, metric, group, period: current, value: stat.current },
      { section, metric, group, period: previous, value: stat.previous },
    ]),
    ...Object.entries(shares).flatMap(([metric, stat]) => [
      shareRow({ section, metric, group, period: current }, stat.current),
      shareRow({ section, metric, group, period: previous }, stat.previous),
    ]),
    ...Object.entries(overview.totals).map(([metric, value]) => ({
      section,
      metric: `total.${metric}`,
      group,
      period: overview.today,
      value,
    })),
    ...overview.daily.flatMap(({ day, ...counts }) =>
      Object.entries(counts).map(([metric, value]) => ({
        section: "daily",
        metric,
        group,
        period: day,
        value,
      })),
    ),
  ];
};

const cellRow = (base: Omit<ReportRow, "value">, cell: RetentionCell): ReportRow =>
  cell.state === "value"
    ? { ...base, value: cell.share, count: cell.count, of: cell.of, low: cell.low, high: cell.high }
    : { ...base, value: null };

/** `group` is the cohort week (or `all`); `period` the day since pairing, `d7`. */
const retentionRows = (retention: RetentionGrid): ReadonlyArray<ReportRow> =>
  retention.rows.flatMap((row) =>
    Object.entries(row.cells).flatMap(([mode, cells]) =>
      cells.map((cell, index) =>
        cellRow(
          {
            section: "retention",
            metric: mode,
            group: row.week,
            period: `d${retention.days[index] ?? index}`,
          },
          cell,
        ),
      ),
    ),
  );

/** `metric` is the area, or `area/event`; `group` the variant when split. */
const featureRows = (features: FeatureUsage): ReadonlyArray<ReportRow> =>
  features.rows.flatMap((row) =>
    row.cells.flatMap((cell, index) => {
      const group = features.groups[index]?.variant ?? "";
      const metric = row.event === null ? row.area : `${row.area}/${row.event}`;
      const base = { section: "features", metric, group };
      return [
        boundedRow({ ...base, period: "d7" }, cell.d7),
        boundedRow({ ...base, period: "d30" }, cell.d30),
      ];
    }),
  );

export const reportRows = (report: UsageRetention): ReadonlyArray<ReportRow> => [
  ...overviewRows(report.overview),
  ...retentionRows(report.retention),
  ...featureRows(report.features),
];

const csvField = (value: string | number | null | undefined) => {
  if (value === null || value === undefined) return "";
  const text = String(value);
  return /[",\n\r]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
};

export const toCsv = (rows: ReadonlyArray<ReportRow>) =>
  [reportColumns, ...rows.map((row) => reportColumns.map((column) => row[column]))]
    .map((fields) => fields.map(csvField).join(","))
    .join("\n");

const usageRetention = Command.make(
  "usage-retention",
  {
    days: Flag.Literals("days", DayRange.literals).pipe(
      Flag.withDescription("The overview's range, against the same span before it"),
      Flag.withDefault("30"),
    ),
    format: Flag.Literals("format", ["json", "csv"]).pipe(Flag.withDefault("json")),
  },
  ({ days, format }) =>
    Effect.gen(function* () {
      const client = yield* (yield* AdminConnection).client;
      const [overview, retention, features] = yield* Effect.all(
        [
          client.analytics.overview({ query: { days } }),
          client.analytics.retention({ query: {} }),
          client.analytics.features({ query: {} }),
        ],
        { concurrency: "unbounded" },
      ).pipe(Effect.mapError(asUserError));
      const report: UsageRetention = { days, overview, retention, features };
      yield* Console.log(
        format === "csv" ? toCsv(reportRows(report)) : JSON.stringify(report, null, 2),
      );
    }),
).pipe(
  Command.withDescription(
    "The overview, weekly retention and feature usage in one go. --days sets the overview's " +
      "range; retention covers every cohort week and features the last 7 and 30 days.",
  ),
);

export const report = Command.make("report").pipe(
  Command.withDescription("Reports built from several reads"),
  Command.withSubcommands([usageRetention]),
);
