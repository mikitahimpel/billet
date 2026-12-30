import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { PairId } from "@billet/contracts-domain/pair-id";

/** Where a row came from: the app's report, the server itself, or the one-off copy of D1. */
export type EventSource = "app" | "server" | "legacy";

/**
 * One row of the Basin table `events`, named as its columns (docs/analytics.md#basin). No user id,
 * pair id, note, text, device or place: a person is their `analytics_id`, a pair its pair hash.
 */
export interface EventRecord {
  /** The app's event id, a server-made UUID, or a key-derived one for a legacy row. Queries count
   * each id once, so a batch the phone sent twice counts once. */
  readonly id: string;
  /** Epoch milliseconds: when the server took the event, or the legacy row's first time. */
  readonly ts: number;
  /** UTC calendar day, `YYYY-MM-DD`. */
  readonly day: string;
  readonly name: MetricEventName;
  readonly detail: string | null;
  /** A price in coins; for a legacy detail row, the day's total. */
  readonly value: number | null;
  /** Null for what has no person (an invite page, a legacy detail row) or a deleted account. */
  readonly analytics_id: string | null;
  /** `pairHashOf` the pair, null before pairing. */
  readonly pair_ref: string | null;
  readonly app_version: string | null;
  readonly os: string | null;
  readonly source: EventSource;
  /** 1, or a legacy row's day count. */
  readonly count: number;
}

/** An event as the server takes it, before its person and pair are replaced by their refs. */
export interface PendingEvent {
  /** Absent for what has no person. */
  readonly userId?: UserId | undefined;
  readonly pairId?: PairId | undefined;
  readonly name: MetricEventName;
  readonly detail?: string | undefined;
  readonly value?: number | undefined;
  /** Present for what the app reported; absent for what the server records. */
  readonly client?: { readonly appVersion: string; readonly os: string } | undefined;
  /** The app's `ClientEventId`. */
  readonly eventId?: string | undefined;
  /** `MetricEvent.onceKey`: the row's id is derived from it. */
  readonly onceKey?: string | undefined;
  readonly at: number;
}

/** Basin. `append` never fails: a lost batch is logged with a fixed label. */
export class EventStore extends Context.Service<
  EventStore,
  { readonly append: (events: ReadonlyArray<PendingEvent>) => Effect.Effect<void> }
>()("@billet/backend-metrics/EventStore") {
  /** Writes nothing. For tests and for a Worker without the stream bound. */
  static readonly silent = Layer.succeed(EventStore, { append: () => Effect.void });
}

/** What the store looked up for an event: its row id, its person's and its pair's refs. */
export interface EventRefs {
  readonly id: string;
  readonly analyticsId: string | null;
  readonly pairRef: string | null;
}

/** The UTC calendar day of a moment, `YYYY-MM-DD`. */
const dayOf = (millis: number): string => new Date(millis).toISOString().slice(0, 10);

export const eventRecordOf = (event: PendingEvent, refs: EventRefs): EventRecord => ({
  id: refs.id,
  ts: event.at,
  day: dayOf(event.at),
  name: event.name,
  detail: event.detail ?? null,
  value: event.value ?? null,
  analytics_id: refs.analyticsId,
  pair_ref: refs.pairRef,
  app_version: event.client?.appVersion ?? null,
  os: event.client?.os ?? null,
  source: event.client === undefined ? "server" : "app",
  count: 1,
});
