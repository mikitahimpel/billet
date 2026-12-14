import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { BuildEventRow } from "./admin-retention.ts";
import type { DetailRow } from "./admin-top-details.ts";

// The admin's reads of Basin's `events` table (docs/analytics.md#basin), as the per person, pair,
// name and day rows the panel's builders already take. Pure: the platform sends the SQL.

export const eventsTable = "analytics.events";

/** Basin SQL's largest LIMIT. A page this full means there may be more. */
export const basinPageSize = 10_000;

/**
 * Each row id once (a batch the phone sent again carries the same ids), and for the days the D1
 * copy covers only its rows: Basin's own writes began on the copy's last day, which D1 counted in
 * full, so its rows from that day on would count twice.
 */
const uniqueEvents = `unique_events AS (
  SELECT * FROM ${eventsTable}
  WHERE source = 'legacy'
     OR day > (SELECT COALESCE(MAX(day), '') FROM ${eventsTable} WHERE source = 'legacy')
  QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY ts) = 1
)`;

const quoted = (text: string) => `'${text.replaceAll("'", "''")}'`;

/** Separates the parts of a page key; no id, name, day or version holds it. */
const keySeparator = "|";

/** Rows per person, pair, name, day, build and system, after the key `after`, in key order. */
export const personRowsSql = (after: string): string => `WITH ${uniqueEvents},
grouped AS (
  SELECT COALESCE(pair_ref, '') AS pair_ref, analytics_id, name, day,
    COALESCE(app_version, '') AS app_version, COALESCE(os, '') AS os,
    SUM(count) AS count, MIN(ts) AS first_at, MAX(ts) AS last_at
  FROM unique_events
  WHERE analytics_id IS NOT NULL
  GROUP BY COALESCE(pair_ref, ''), analytics_id, name, day, COALESCE(app_version, ''),
    COALESCE(os, '')
),
keyed AS (
  SELECT *, CONCAT_WS('${keySeparator}', day, pair_ref, analytics_id, name, app_version, os) AS k
  FROM grouped
)
SELECT pair_ref, analytics_id, name, day, app_version, os, count, first_at, last_at, k
FROM keyed WHERE k > ${quoted(after)} ORDER BY k LIMIT ${basinPageSize}`;

/** Rows per name, detail and day: the count and the sum of values (prices in coins). */
export const detailRowsSql = (after: string): string => `WITH ${uniqueEvents},
grouped AS (
  SELECT name, detail, day, SUM(count) AS count, SUM(COALESCE(value, 0)) AS total
  FROM unique_events
  WHERE detail IS NOT NULL
  GROUP BY name, detail, day
),
keyed AS (SELECT *, CONCAT_WS('${keySeparator}', day, name, detail) AS k FROM grouped)
SELECT name, detail, day, count, total, k
FROM keyed WHERE k > ${quoted(after)} ORDER BY k LIMIT ${basinPageSize}`;

/** A person row as Basin SQL answers it; numbers may come back as strings (int64). */
export interface BasinPersonRow {
  readonly pair_ref: string;
  readonly analytics_id: string;
  readonly name: MetricEventName;
  readonly day: string;
  readonly app_version: string;
  readonly os: string;
  readonly count: number | string;
  readonly first_at: number | string;
  readonly last_at: number | string;
}

export interface BasinDetailRow {
  readonly name: MetricEventName;
  readonly detail: string;
  readonly day: string;
  readonly count: number | string;
  readonly total: number | string;
}

const orNull = (text: string) => (text === "" ? null : text);

/**
 * One row per pair, person, name and day, as `pair_events` kept them: counts summed, the build and
 * system of the day's latest report. `pairIdOf` turns a pair hash back into the pair id the
 * panel joins on (variants, the pair page); a hash with no live pair stays as it is.
 */
export const personRowsOf = (
  rows: ReadonlyArray<BasinPersonRow>,
  pairIdOf: (pairRef: string) => string,
): ReadonlyArray<BuildEventRow> => {
  const merged = new Map<string, BuildEventRow>();
  for (const row of rows) {
    const key = [row.day, row.pair_ref, row.analytics_id, row.name].join(keySeparator);
    const count = Number(row.count);
    const firstAt = Number(row.first_at);
    const lastAt = Number(row.last_at);
    const before = merged.get(key);
    const latest = before === undefined || lastAt >= (before.lastAt ?? before.firstAt);
    const client = latest && row.app_version !== "" ? row : undefined;
    merged.set(key, {
      pairId: row.pair_ref === "" ? "" : pairIdOf(row.pair_ref),
      userId: row.analytics_id,
      name: row.name,
      day: row.day,
      count: (before?.count ?? 0) + count,
      firstAt: Math.min(before?.firstAt ?? firstAt, firstAt),
      lastAt: Math.max(before?.lastAt ?? lastAt, lastAt),
      appVersion: client === undefined ? (before?.appVersion ?? null) : orNull(client.app_version),
      os: client === undefined ? (before?.os ?? null) : orNull(client.os),
    });
  }
  return [...merged.values()].toSorted((a, b) => a.day.localeCompare(b.day));
};

export const detailRowsOf = (rows: ReadonlyArray<BasinDetailRow>): ReadonlyArray<DetailRow> =>
  rows
    .map((row) => ({
      name: row.name,
      detail: row.detail,
      day: row.day,
      count: Number(row.count),
      total: Number(row.total),
    }))
    .toSorted((a, b) => a.day.localeCompare(b.day));
