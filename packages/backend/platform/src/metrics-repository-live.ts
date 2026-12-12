import { and, asc, gte, inArray, lt, sql } from "drizzle-orm";
import { Effect, Layer, Schema } from "effect";
import { utcDay } from "@billet/backend-metrics/metrics";
import { MetricsUnavailable } from "@billet/backend-metrics/metrics-error";
import {
  eventIdWindowDays,
  type MetricOccurrence,
  MetricsRepository,
  StoredDetail,
  StoredInstall,
  StoredMetric,
} from "@billet/backend-metrics/metrics-repository";
import { atomically, type DirectoryDatabase, openDirectoryDatabase } from "./directory-database.ts";
import { appInstalls, eventDetails, pairEvents, reportedEvents } from "./directory-schema.ts";
import { spanMethods } from "@billet/backend-observability/span-methods";

// A storage error can quote bound values, so nothing from it survives this label.
const unavailable = (cause: unknown) =>
  new MetricsUnavailable({ reason: "directory-unavailable", cause });

const guarded = <A, E>(effect: Effect.Effect<A, E>) => Effect.mapError(effect, unavailable);

const decodeRows = Schema.decodeUnknownEffect(Schema.Array(StoredMetric));
const decodeDetails = Schema.decodeUnknownEffect(Schema.Array(StoredDetail));
const decodeInstalls = Schema.decodeUnknownEffect(Schema.Array(StoredInstall));

const detailStatement = (
  db: DirectoryDatabase,
  row: { name: string; detail: string; day: string; total: number },
) =>
  db
    .insert(eventDetails)
    .values({ ...row, count: 1 })
    .onConflictDoUpdate({
      target: [eventDetails.name, eventDetails.detail, eventDetails.day],
      set: {
        count: sql`${eventDetails.count} + 1`,
        total: sql`${eventDetails.total} + ${row.total}`,
      },
    });

const statementsOf =
  (db: DirectoryDatabase) =>
  ({ pairId, userId, name, at, detail, value, client }: MetricOccurrence) => {
    const day = utcDay(at);
    const appVersion = client?.appVersion ?? null;
    const os = client?.os ?? null;
    const person = db
      .insert(pairEvents)
      .values({ pairId, userId, name, day, count: 1, firstAt: at, lastAt: at, appVersion, os })
      .onConflictDoUpdate({
        target: [pairEvents.pairId, pairEvents.userId, pairEvents.name, pairEvents.day],
        set: {
          count: sql`${pairEvents.count} + 1`,
          lastAt: sql`max(${pairEvents.lastAt}, ${at})`,
          // A report without client info keeps what is there.
          appVersion: sql`coalesce(excluded.app_version, ${pairEvents.appVersion})`,
          os: sql`coalesce(excluded.os, ${pairEvents.os})`,
        },
      });
    if (detail === undefined) return [person];
    return [person, detailStatement(db, { name, detail, day, total: value ?? 0 })];
  };

const dayMillis = 86_400_000;

const idKey = ({ userId, eventId }: MetricOccurrence) => `${userId}/${eventId}`;

/** The first of each id in the list, and every occurrence without one. */
const withoutRepeats = (occurrences: ReadonlyArray<MetricOccurrence>) => {
  const seen = new Set<string>();
  const kept: Array<MetricOccurrence> = [];
  for (const occurrence of occurrences) {
    const key = idKey(occurrence);
    if (occurrence.eventId !== undefined && seen.has(key)) continue;
    seen.add(key);
    kept.push(occurrence);
  }
  return kept;
};

const countedKeys = (
  db: DirectoryDatabase,
  occurrences: ReadonlyArray<MetricOccurrence>,
  since: number,
) => {
  const ids = occurrences.flatMap(({ eventId }) => (eventId === undefined ? [] : [eventId]));
  if (ids.length === 0) return Effect.succeed(new Set<string>());
  return db
    .select({ userId: reportedEvents.userId, eventId: reportedEvents.eventId })
    .from(reportedEvents)
    .where(and(inArray(reportedEvents.eventId, ids), gte(reportedEvents.at, since)))
    .pipe(Effect.map((rows) => new Set(rows.map((row) => `${row.userId}/${row.eventId}`))));
};

/**
 * Old ids go first so a stale row can't collide with a new one. The ids go in with a plain
 * insert: should two requests carry the same id at once, the second batch fails whole instead of
 * counting twice.
 */
const idStatements = (
  db: DirectoryDatabase,
  occurrences: ReadonlyArray<MetricOccurrence>,
  since: number,
) => {
  const identified = occurrences.flatMap(({ userId, eventId, at }) =>
    eventId === undefined ? [] : [{ userId, eventId, at }],
  );
  if (identified.length === 0) return [];
  const userIds = [...new Set(identified.map(({ userId }) => userId))];
  return [
    db
      .delete(reportedEvents)
      .where(and(inArray(reportedEvents.userId, userIds), lt(reportedEvents.at, since))),
    db.insert(reportedEvents).values(identified),
  ];
};

const makeMetricsRepository = (db: DirectoryDatabase): MetricsRepository["Service"] => {
  const statements = statementsOf(db);
  const recordMany = (occurrences: ReadonlyArray<MetricOccurrence>) =>
    Effect.gen(function* () {
      const latest = Math.max(...occurrences.map(({ at }) => at));
      const since = latest - eventIdWindowDays * dayMillis;
      const unique = withoutRepeats(occurrences);
      const counted = yield* countedKeys(db, unique, since);
      const fresh = unique.filter(
        (occurrence) => occurrence.eventId === undefined || !counted.has(idKey(occurrence)),
      );
      if (fresh.length === 0) return fresh;
      yield* atomically(db, [...idStatements(db, fresh, since), ...fresh.flatMap(statements)]);
      return fresh;
    });
  return MetricsRepository.of(
    spanMethods("MetricsRepository", {
      // The add happens in the database, so two concurrent records both count.
      record: (occurrence) => guarded(atomically(db, statements(occurrence))).pipe(Effect.asVoid),
      // One read of the ids, then one D1 round trip for the whole report; all or none.
      recordMany: (occurrences) =>
        occurrences.length === 0 ? Effect.succeed([]) : guarded(recordMany(occurrences)),
      recordDetail: ({ name, detail, at }) =>
        guarded(detailStatement(db, { name, detail, day: utcDay(at), total: 0 })).pipe(
          Effect.asVoid,
        ),
      recordInstall: (install) =>
        guarded(db.insert(appInstalls).values(install).onConflictDoNothing()).pipe(Effect.asVoid),
      installs: guarded(
        db
          .select()
          .from(appInstalls)
          .orderBy(asc(appInstalls.at))
          .pipe(Effect.flatMap(decodeInstalls)),
      ),
      all: guarded(
        db
          .select()
          .from(pairEvents)
          .orderBy(asc(pairEvents.day), asc(pairEvents.pairId))
          .pipe(Effect.flatMap(decodeRows)),
      ),
      details: guarded(
        db
          .select()
          .from(eventDetails)
          .orderBy(asc(eventDetails.day), asc(eventDetails.name))
          .pipe(Effect.flatMap(decodeDetails)),
      ),
    }),
  );
};

/** Build it once per request, as `openDirectoryDatabase` asks. */
export const MetricsRepositoryLive = (binding: D1Database): Layer.Layer<MetricsRepository> =>
  Layer.effect(
    MetricsRepository,
    Effect.map(openDirectoryDatabase(binding), makeMetricsRepository),
  );
