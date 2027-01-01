import { basinPageSize, eventsTable } from "./basin-events.ts";

// The rows a journey is counted from: each event of its step names once, per name, detail, person
// and pair at most `perGroupCap`, the earliest first. Steps and filters are matched in the engine
// (journey-funnel.ts), so one row may serve two steps and the SQL holds no journey logic.

/**
 * A person rarely does one thing with one detail more often than this in a quarter. Past it, later
 * occurrences are dropped, which can only place a step later than it was, never earlier; the
 * report says when it happened (`capped`).
 */
export const perGroupCap = 200;

export interface JourneyRowsQuery {
  readonly names: ReadonlyArray<string>;
  /** UTC days, both included; `from` null is all time. */
  readonly from: string | null;
  readonly to: string;
}

const quoted = (text: string) => `'${text.replaceAll("'", "''")}'`;

const keySeparator = "|";

export const journeyRowsSql = (query: JourneyRowsQuery, after: string): string => {
  const names = query.names.map(quoted).join(", ");
  const from = query.from === null ? "" : `AND day >= ${quoted(query.from)}`;
  return `WITH unique_events AS (
  SELECT id, ts, name, detail, analytics_id, pair_ref, app_version, os, source
  FROM ${eventsTable}
  WHERE name IN (${names}) ${from} AND day <= ${quoted(query.to)}
    AND (analytics_id IS NOT NULL OR pair_ref IS NOT NULL)
    AND (source = 'legacy'
      OR day > (SELECT COALESCE(MAX(day), '') FROM ${eventsTable} WHERE source = 'legacy'))
  QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY ts) = 1
),
ranked AS (
  SELECT *, ROW_NUMBER() OVER (
    PARTITION BY name, COALESCE(detail, ''), COALESCE(analytics_id, ''), COALESCE(pair_ref, '')
    ORDER BY ts) AS rn
  FROM unique_events
),
keyed AS (
  SELECT id, ts, name, COALESCE(detail, '') AS detail, COALESCE(analytics_id, '') AS analytics_id,
    COALESCE(pair_ref, '') AS pair_ref, COALESCE(app_version, '') AS app_version,
    COALESCE(os, '') AS os, source, rn,
    CONCAT_WS('${keySeparator}', name, COALESCE(detail, ''), COALESCE(analytics_id, ''),
      COALESCE(pair_ref, ''), CAST(ts AS VARCHAR), id) AS k
  FROM ranked WHERE rn <= ${perGroupCap}
)
SELECT ts, name, detail, analytics_id, pair_ref, app_version, os, source, rn, k
FROM keyed WHERE k > ${quoted(after)} ORDER BY k LIMIT ${basinPageSize}`;
};

/** A row as Basin SQL answers it; numbers may come back as strings (int64). */
export interface BasinJourneyRow {
  readonly ts: number | string;
  readonly name: string;
  readonly detail: string;
  readonly analytics_id: string;
  readonly pair_ref: string;
  readonly app_version: string;
  readonly os: string;
  readonly source: string;
  readonly rn: number | string;
}

/** One event as the engine takes it. Empty strings stand for "none". */
export interface JourneyEventRow {
  readonly at: number;
  readonly name: string;
  readonly detail: string;
  readonly userId: string;
  readonly pairId: string;
  readonly appVersion: string;
  readonly os: string;
  readonly platform: "ios" | "web";
  /** The row was the last its group kept (`perGroupCap`). */
  readonly capped: boolean;
}

export const journeyRowsOf = (
  rows: ReadonlyArray<BasinJourneyRow>,
  pairIdOf: (pairRef: string) => string,
): ReadonlyArray<JourneyEventRow> =>
  rows.map((row) => ({
    at: Number(row.ts),
    name: row.name,
    detail: row.detail,
    userId: row.analytics_id,
    pairId: row.pair_ref === "" ? "" : pairIdOf(row.pair_ref),
    appVersion: row.app_version,
    os: row.os,
    platform: row.source === "web" ? "web" : "ios",
    capped: Number(row.rn) >= perGroupCap,
  }));
