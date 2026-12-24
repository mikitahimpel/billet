import { addDays, type FlagRow } from "@billet/backend-metrics/funnel";
import type { TrendMetric, TrendQuery } from "@billet/contracts-admin-api/trends";
import { minimumGroup, weekOf, type BuildEventRow } from "./admin-retention.ts";

export interface TrendPoint {
  /** The day, or the Monday of the week. */
  readonly start: string;
  /** Null when under `minimumGroup` pairs or people did it: "too few". */
  readonly value: number | null;
  /** The same point one period earlier. */
  readonly previous: number | null;
}

export interface TrendGroup {
  readonly group: string;
  readonly total: number | null;
  readonly previousTotal: number | null;
  readonly points: ReadonlyArray<TrendPoint>;
}

export interface Trends {
  readonly today: string;
  readonly query: TrendQuery;
  readonly from: string;
  readonly previousFrom: string;
  readonly groups: ReadonlyArray<TrendGroup>;
  readonly experiments: ReadonlyArray<string>;
}

/** Most groups shown; the rest are added up as `other`. */
const maxGroups = 8;

interface Bucket {
  count: number;
  people: Set<string>;
  pairs: Set<string>;
  /** Pairs, or people for what happened before pairing: who a "too few" counts. */
  units: Set<string>;
}

const emptyBucket = (): Bucket => ({
  count: 0,
  people: new Set(),
  pairs: new Set(),
  units: new Set(),
});

const valueOf = (bucket: Bucket | undefined, metric: TrendMetric): number | null => {
  if (bucket === undefined || bucket.units.size < minimumGroup) return null;
  switch (metric) {
    case "count":
      return bucket.count;
    case "people":
      return bucket.people.size;
    case "pairs":
      return bucket.pairs.size;
    case "perPair":
      return bucket.pairs.size < minimumGroup ? null : bucket.count / bucket.pairs.size;
  }
};

export const buildTrends = (
  events: ReadonlyArray<BuildEventRow>,
  flags: ReadonlyArray<FlagRow>,
  today: string,
  query: TrendQuery,
): Trends => {
  const days = Number(query.range);
  const from = addDays(today, -days + 1);
  const previousFrom = addDays(from, -days);
  const startOf = (day: string) => (query.interval === "week" ? weekOf(day) : day);

  // A server-recorded row carries no build; take the person's build from their other rows that day.
  const buildOfDay = new Map<string, { appVersion: string | null; os: string | null }>();
  for (const row of events) {
    if (row.appVersion !== undefined && row.appVersion !== null) {
      buildOfDay.set(`${row.userId}|${row.day}`, {
        appVersion: row.appVersion,
        os: row.os ?? null,
      });
    }
  }
  const variantOf =
    query.split === "variant"
      ? new Map(
          flags
            .filter((flag) => flag.experimentKey === query.key)
            .map((flag) => [flag.pairId, flag.variant]),
        )
      : undefined;
  const groupOf = (row: BuildEventRow): string => {
    switch (query.split) {
      case "none":
        return "all";
      case "variant":
        return variantOf?.get(row.pairId) ?? "not in it";
      case "version":
        return (
          row.appVersion ?? buildOfDay.get(`${row.userId}|${row.day}`)?.appVersion ?? "unknown"
        );
      case "os":
        return row.os ?? buildOfDay.get(`${row.userId}|${row.day}`)?.os ?? "unknown";
    }
  };

  // Buckets per group and start, for both periods; and the same over each whole period.
  const buckets = new Map<string, Map<string, Bucket>>();
  const totals = new Map<string, { current: Bucket; previous: Bucket }>();
  for (const row of events) {
    if (row.name !== query.event || row.day < previousFrom || row.day > today) continue;
    const group = groupOf(row);
    const byStart = buckets.get(group) ?? new Map<string, Bucket>();
    const start = startOf(row.day);
    const bucket = byStart.get(start) ?? emptyBucket();
    const total = totals.get(group) ?? { current: emptyBucket(), previous: emptyBucket() };
    for (const target of [bucket, row.day >= from ? total.current : total.previous]) {
      target.count += row.count;
      target.people.add(row.userId);
      if (row.pairId !== "") target.pairs.add(row.pairId);
      target.units.add(row.pairId === "" ? `person:${row.userId}` : row.pairId);
    }
    byStart.set(start, bucket);
    buckets.set(group, byStart);
    totals.set(group, total);
  }

  const starts: Array<string> = [];
  for (let offset = 0; offset < days; offset += 1) {
    const start = startOf(addDays(from, offset));
    if (starts.at(-1) !== start) starts.push(start);
  }
  // The same point one period earlier, on its own week's Monday for weeks.
  const before = (start: string) => startOf(addDays(start, -days));

  const pointOf = (group: string, start: string): TrendPoint => {
    const valueAt = (at: string) => valueOf(buckets.get(group)?.get(at), query.metric);
    return { start, value: valueAt(start), previous: valueAt(before(start)) };
  };

  const names = new Set(totals.keys());
  const ranked = [...names].toSorted(
    (a, b) =>
      (totals.get(b)?.current.count ?? 0) - (totals.get(a)?.current.count ?? 0) ||
      a.localeCompare(b),
  );
  const shown = ranked.slice(0, maxGroups);
  const rest = ranked.slice(maxGroups);
  if (rest.length > 0) {
    const other = new Map<string, Bucket>();
    const otherTotal = { current: emptyBucket(), previous: emptyBucket() };
    const merge = (into: Bucket, from: Bucket) => {
      into.count += from.count;
      for (const key of ["people", "pairs", "units"] as const)
        for (const value of from[key]) into[key].add(value);
    };
    for (const group of rest) {
      for (const [start, bucket] of buckets.get(group) ?? []) {
        const target = other.get(start) ?? emptyBucket();
        merge(target, bucket);
        other.set(start, target);
      }
      const total = totals.get(group);
      if (total !== undefined) {
        merge(otherTotal.current, total.current);
        merge(otherTotal.previous, total.previous);
      }
    }
    buckets.set("other", other);
    totals.set("other", otherTotal);
    shown.push("other");
  }

  return {
    today,
    query,
    from,
    previousFrom,
    groups: shown.map((group) => ({
      group,
      total: valueOf(totals.get(group)?.current, query.metric),
      previousTotal: valueOf(totals.get(group)?.previous, query.metric),
      points: starts.map((start) => pointOf(group, start)),
    })),
    experiments: [...new Set(flags.map(({ experimentKey }) => experimentKey))].toSorted(),
  };
};
