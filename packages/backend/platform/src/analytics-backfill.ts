import { Effect, Schema } from "effect";
import { Digest } from "effect/crypto";
import { pairHashOf } from "@billet/backend-metrics/analytics";
import type { EventRecord } from "@billet/backend-metrics/event-store";
import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { analyticsIdsOf } from "./event-store-live.ts";
import type { EventStream } from "./worker-env.ts";

// The one-off copy of D1's counters into Basin (docs/analytics.md#backfill). Each cron run sends up
// to `batchesPerRun` batches; a batch's rows are sent before its cursor moves, so a run that dies
// half way sends that batch again, and the queries count each row id once.

/** Rows per stream `send`: well under the stream's 5 MB request limit (rows are ~300 bytes). */
const batchSize = 500;
/** Batches per cron run, so a run stays far inside a Worker's subrequest and CPU limits. */
const batchesPerRun = 20;

export type BackfillSource = "pair_events" | "event_details";

export interface PairEventRow {
  readonly pair_id: string;
  readonly user_id: string;
  readonly name: MetricEventName;
  readonly day: string;
  readonly count: number;
  readonly first_at: number;
  readonly app_version: string | null;
  readonly os: string | null;
}

export interface DetailEventRow {
  readonly name: MetricEventName;
  readonly detail: string;
  readonly day: string;
  readonly count: number;
  readonly total: number;
}

/** An `analytics_backfill` row. */
export const StoredBackfillMarker = Schema.Struct({
  source: Schema.Literals(["pair_events", "event_details"]),
  through: Schema.String,
  /** The JSON of the last copied row's key. */
  cursor: Schema.String,
  sent: Schema.Int,
  doneAt: Schema.NullOr(Schema.Int),
});

interface Marker {
  readonly through: string;
  readonly cursor: string;
  readonly sent: number;
  readonly done_at: number | null;
}

/** The UTC calendar day of a moment, `YYYY-MM-DD`. */
const dayOf = (millis: number): string => new Date(millis).toISOString().slice(0, 10);

/** A legacy row's id: the same key always gives the same id, so a resend counts once. */
export const legacyIdOf = (source: BackfillSource, key: ReadonlyArray<string>) =>
  Effect.gen(function* () {
    const digest = yield* Digest.Digest;
    const bytes = new TextEncoder().encode(`legacy:${source}:${key.join("\u0000")}`);
    const hex = yield* digest.digestHex(Digest.sha256, bytes).pipe(Effect.orDie);
    return `legacy-${hex.slice(0, 32)}`;
  });

const pairEventKey = (row: PairEventRow) => [row.day, row.pair_id, row.user_id, row.name];
const detailKey = (row: DetailEventRow) => [row.day, row.name, row.detail];

export const legacyPairEventRecord = (
  row: PairEventRow,
  refs: {
    readonly id: string;
    readonly analyticsId: string | null;
    readonly pairRef: string | null;
  },
): EventRecord => ({
  id: refs.id,
  ts: row.first_at,
  day: row.day,
  name: row.name,
  detail: null,
  value: null,
  analytics_id: refs.analyticsId,
  pair_ref: refs.pairRef,
  app_version: row.app_version,
  os: row.os,
  source: "legacy",
  count: row.count,
});

/** `event_details` has no person: its rows stand alone, with the day's sum as the value. */
export const legacyDetailRecord = (row: DetailEventRow, id: string): EventRecord => ({
  id,
  ts: Date.parse(`${row.day}T00:00:00Z`),
  day: row.day,
  name: row.name,
  detail: row.detail,
  value: row.total,
  analytics_id: null,
  pair_ref: null,
  app_version: null,
  os: null,
  source: "legacy",
  count: row.count,
});

const pairEventPage = (db: D1Database, cursor: ReadonlyArray<string>, through: string) =>
  db
    .prepare(
      `SELECT pair_id, user_id, name, day, count, first_at, app_version, os FROM pair_events
       WHERE (day, pair_id, user_id, name) > (?1, ?2, ?3, ?4) AND day <= ?5
       ORDER BY day, pair_id, user_id, name LIMIT ?6`,
    )
    .bind(cursor[0] ?? "", cursor[1] ?? "", cursor[2] ?? "", cursor[3] ?? "", through, batchSize)
    .all<PairEventRow>();

const detailPage = (db: D1Database, cursor: ReadonlyArray<string>, through: string) =>
  db
    .prepare(
      `SELECT name, detail, day, count, total FROM event_details
       WHERE (day, name, detail) > (?1, ?2, ?3) AND day <= ?4
       ORDER BY day, name, detail LIMIT ?5`,
    )
    .bind(cursor[0] ?? "", cursor[1] ?? "", cursor[2] ?? "", through, batchSize)
    .all<DetailEventRow>();

const pairEventRecords = (db: D1Database, rows: ReadonlyArray<PairEventRow>) =>
  Effect.gen(function* () {
    const people = yield* analyticsIdsOf(db, [...new Set(rows.map(({ user_id }) => user_id))]);
    return yield* Effect.forEach(rows, (row) =>
      Effect.gen(function* () {
        const id = yield* legacyIdOf("pair_events", pairEventKey(row));
        const pairRef = row.pair_id === "" ? null : yield* pairHashOf(row.pair_id as PairId);
        return legacyPairEventRecord(row, {
          id,
          analyticsId: people.get(row.user_id) ?? null,
          pairRef,
        });
      }),
    );
  });

const detailRecords = (rows: ReadonlyArray<DetailEventRow>) =>
  Effect.forEach(rows, (row) =>
    legacyIdOf("event_details", detailKey(row)).pipe(
      Effect.map((id) => legacyDetailRecord(row, id)),
    ),
  );

const readMarker = (db: D1Database, source: BackfillSource) =>
  Effect.tryPromise(() =>
    db
      .prepare("SELECT through, cursor, sent, done_at FROM analytics_backfill WHERE source = ?")
      .bind(source)
      .first<Marker>(),
  );

/** The first run fixes `through` at its own day: Basin's writes began with this deploy. */
const startMarker = (db: D1Database, source: BackfillSource, today: string) =>
  Effect.tryPromise(() =>
    db
      .prepare(
        `INSERT INTO analytics_backfill (source, through, cursor, sent) VALUES (?, ?, '[]', 0)
         ON CONFLICT (source) DO NOTHING`,
      )
      .bind(source, today)
      .run(),
  ).pipe(Effect.andThen(readMarker(db, source)));

const moveMarker = (
  db: D1Database,
  source: BackfillSource,
  cursor: ReadonlyArray<string>,
  sent: number,
  doneAt: number | null,
) =>
  Effect.tryPromise(() =>
    db
      .prepare(
        "UPDATE analytics_backfill SET cursor = ?, sent = sent + ?, done_at = ? WHERE source = ?",
      )
      .bind(JSON.stringify(cursor), sent, doneAt, source)
      .run(),
  );

/**
 * One source's batches for this run. The marker's own day is copied only once it has ended: until
 * then D1 is still counting it.
 */
const copySource = (db: D1Database, stream: EventStream, source: BackfillSource, now: number) =>
  Effect.gen(function* () {
    const today = dayOf(now);
    const marker = yield* startMarker(db, source, today);
    if (marker === null || marker.done_at !== null) return;
    const dayEnded = today > marker.through;
    const lastDay = dayEnded ? marker.through : dayOf(now - 86_400_000);
    let cursor = JSON.parse(marker.cursor) as ReadonlyArray<string>;
    for (let batch = 0; batch < batchesPerRun; batch++) {
      const sent = yield* copyBatch(db, stream, source, cursor, lastDay);
      const finished = sent.rows < batchSize;
      const doneAt = finished && dayEnded ? now : null;
      yield* moveMarker(db, source, sent.cursor, sent.rows, doneAt);
      cursor = sent.cursor;
      if (finished) return;
    }
  });

const copyBatch = (
  db: D1Database,
  stream: EventStream,
  source: BackfillSource,
  cursor: ReadonlyArray<string>,
  lastDay: string,
) =>
  Effect.gen(function* () {
    if (source === "pair_events") {
      const { results } = yield* Effect.tryPromise(() => pairEventPage(db, cursor, lastDay));
      const records = yield* pairEventRecords(db, results);
      if (records.length > 0) yield* Effect.tryPromise(() => stream.send(records));
      const last = results.at(-1);
      return { rows: results.length, cursor: last === undefined ? cursor : pairEventKey(last) };
    }
    const { results } = yield* Effect.tryPromise(() => detailPage(db, cursor, lastDay));
    const records = yield* detailRecords(results);
    if (records.length > 0) yield* Effect.tryPromise(() => stream.send(records));
    const last = results.at(-1);
    return { rows: results.length, cursor: last === undefined ? cursor : detailKey(last) };
  });

/** The cron's job. Without the stream bound there is nowhere to copy to. Never throws. */
export const runAnalyticsBackfill = (
  db: D1Database,
  stream: EventStream | undefined,
  now: number,
): Promise<void> =>
  stream === undefined
    ? Promise.resolve()
    : Effect.runPromise(
        Effect.forEach(
          ["pair_events", "event_details"] as const,
          (source) => copySource(db, stream, source, now),
          { discard: true },
        ).pipe(
          Effect.provide(Digest.layerWebCrypto),
          // A D1 error can quote bound values, so only a fixed label is logged.
          Effect.catchCause(() => Effect.logWarning("analytics backfill stopped")),
        ),
      );

/** Both sources copied: the admin may read Basin alone. */
export const backfillDone = (db: D1Database): Promise<boolean> =>
  db
    .prepare("SELECT count(*) AS done FROM analytics_backfill WHERE done_at IS NOT NULL")
    .first<{ done: number }>()
    .then((row) => (row?.done ?? 0) === 2);
