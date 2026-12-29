import { Effect, Layer } from "effect";
import { Digest } from "effect/crypto";
import { onceIdOf, pairHashOf } from "@billet/backend-metrics/analytics";
import {
  type EventRecord,
  eventRecordOf,
  EventStore,
  type PendingEvent,
} from "@billet/backend-metrics/event-store";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { spanMethods } from "@billet/backend-observability/span-methods";
import type { EventStream } from "./worker-env.ts";

/** Each person's `users.analytics_id`, made on the first event. A deleted account has none. */
export const analyticsIdsOf = (db: D1Database, userIds: ReadonlyArray<string>) =>
  Effect.tryPromise(async () => {
    const ids = new Map<string, string>();
    if (userIds.length === 0) return ids;
    const read = userIds.map((userId) =>
      db.prepare("SELECT id, analytics_id FROM users WHERE id = ?").bind(userId),
    );
    const found = await db.batch<{ id: string; analytics_id: string | null }>(read);
    const missing: Array<string> = [];
    for (const row of found.flatMap(({ results }) => results)) {
      if (row.analytics_id === null) missing.push(row.id);
      else ids.set(row.id, row.analytics_id);
    }
    if (missing.length === 0) return ids;
    // `coalesce` keeps an id another request set meanwhile; RETURNING reads the one that won.
    const made = missing.map((userId) =>
      db
        .prepare(
          `UPDATE users SET analytics_id = coalesce(analytics_id, ?2) WHERE id = ?1
           RETURNING id, analytics_id`,
        )
        .bind(userId, crypto.randomUUID()),
    );
    const updated = await db.batch<{ id: string; analytics_id: string }>(made);
    for (const row of updated.flatMap(({ results }) => results)) ids.set(row.id, row.analytics_id);
    return ids;
  });

const pairRefsOf = (pairIds: ReadonlyArray<PairId>) =>
  Effect.forEach(pairIds, (pairId) =>
    pairHashOf(pairId).pipe(Effect.map((hash) => [pairId, hash] as const)),
  ).pipe(Effect.map((entries) => new Map<string, string>(entries)));

/** The app's id, one derived from the event's `onceKey`, or a new one. */
const idOf = (event: PendingEvent): Effect.Effect<string, never, Digest.Digest> => {
  if (event.eventId !== undefined) return Effect.succeed(event.eventId);
  if (event.onceKey !== undefined) return onceIdOf(event.onceKey);
  return Effect.sync(() => crypto.randomUUID());
};

const recordsOf = (
  db: D1Database,
  events: ReadonlyArray<PendingEvent>,
): Effect.Effect<ReadonlyArray<EventRecord>, unknown, Digest.Digest> =>
  Effect.gen(function* () {
    const userIds = [...new Set(events.flatMap(({ userId }) => (userId ? [userId] : [])))];
    const pairIds = [...new Set(events.flatMap(({ pairId }) => (pairId ? [pairId] : [])))];
    const people = yield* analyticsIdsOf(db, userIds);
    const pairs = yield* pairRefsOf(pairIds);
    return yield* Effect.forEach(events, (event) =>
      idOf(event).pipe(
        Effect.map((id) =>
          eventRecordOf(event, {
            id,
            analyticsId: event.userId === undefined ? null : (people.get(event.userId) ?? null),
            pairRef: event.pairId === undefined ? null : (pairs.get(event.pairId) ?? null),
          }),
        ),
      ),
    );
  });

/** Without the stream bound (a local test Worker, a deploy without Basin) nothing is sent. */
export const EventStoreLive = (
  stream: EventStream | undefined,
  db: D1Database,
): Layer.Layer<EventStore> =>
  stream === undefined
    ? EventStore.silent
    : Layer.succeed(
        EventStore,
        spanMethods("EventStore", {
          append: (events) =>
            events.length === 0
              ? Effect.void
              : recordsOf(db, events).pipe(
                  Effect.flatMap((records) => Effect.tryPromise(() => stream.send(records))),
                  Effect.provide(Digest.layerWebCrypto),
                  // A D1 or stream error can quote bound values, so only a fixed label is logged.
                  Effect.catchCause(() => Effect.logWarning("events not sent to basin")),
                ),
        }),
      );
