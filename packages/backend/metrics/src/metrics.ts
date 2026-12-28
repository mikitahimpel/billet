import { Clock, Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { InstallReport } from "@billet/contracts-http-api/installs";
import { EventStore, type PendingEvent } from "./event-store.ts";
import { type MetricOccurrence, MetricsRepository } from "./metrics-repository.ts";

/** The UTC calendar day of a moment, `YYYY-MM-DD`. */
export const utcDay = (millis: number): string => new Date(millis).toISOString().slice(0, 10);

export interface MetricEvent {
  readonly userId: UserId;
  /** Absent before the person has a partner. */
  readonly pairId?: PairId | undefined;
  readonly name: MetricEventName;
  readonly detail?: string | undefined;
  readonly value?: number | undefined;
  /** `clientInfoOf`, for what the app reports; absent for what the server records. */
  readonly client?: { readonly appVersion: string; readonly os: string } | undefined;
  /** The app's `ClientEventId`, so a retried report counts once. */
  readonly eventId?: string | undefined;
}

const occurrenceOf = (
  { userId, pairId, name, detail, value, client, eventId }: MetricEvent,
  at: number,
): MetricOccurrence => ({
  pairId: pairId ?? "",
  userId,
  name,
  at,
  detail,
  value,
  client,
  eventId,
});

const pendingOf = (
  { userId, pairId, name, detail, value, client, eventId }: MetricEvent,
  at: number,
): PendingEvent => ({ userId, pairId, name, detail, value, client, eventId, at });

/** The events behind the occurrences a repository counted; it answers the objects it was given. */
const countedEvents = (
  occurrences: ReadonlyArray<readonly [MetricOccurrence, MetricEvent]>,
  counted: ReadonlyArray<MetricOccurrence>,
): ReadonlyArray<MetricEvent> => {
  const eventOf = new Map(occurrences);
  return counted.flatMap((occurrence) => {
    const event = eventOf.get(occurrence);
    return event === undefined ? [] : [event];
  });
};

/**
 * `record` never fails: a broken counter is logged with a fixed label and the request carries on.
 * Every event goes to D1's counters and to Basin (`EventStore`).
 */
export class Metrics extends Context.Service<
  Metrics,
  {
    readonly record: (event: MetricEvent) => Effect.Effect<void>;
    /** `record` of each at one moment, in one storage round trip: all or none. Answers the ones
     * counted, leaving out an event whose id was counted before. When storage fails it answers
     * them all, so Analytics Engine still gets what D1 lost. Basin is sent all of them. */
    readonly recordMany: (
      events: ReadonlyArray<MetricEvent>,
    ) => Effect.Effect<ReadonlyArray<MetricEvent>>;
    /** Counts a detail with no person behind it: in `event_details`, and in Basin with no person. */
    readonly recordDetail: (name: MetricEventName, detail: string) => Effect.Effect<void>;
    /** An install's first launch (`AppFirstLaunched`), kept once per install id. */
    readonly recordInstall: (
      report: InstallReport,
      client: { readonly appVersion: string; readonly os: string },
    ) => Effect.Effect<void>;
  }
>()("@billet/backend-metrics/Metrics") {
  static readonly layer: Layer.Layer<Metrics, never, MetricsRepository | EventStore> = Layer.effect(
    Metrics,
    Effect.gen(function* () {
      const repository = yield* MetricsRepository;
      const store = yield* EventStore;
      return Metrics.of({
        record: (event) =>
          Effect.gen(function* () {
            const at = yield* Clock.currentTimeMillis;
            yield* repository
              .record(occurrenceOf(event, at))
              .pipe(Effect.catchCause(() => Effect.logWarning("metric not recorded")));
            yield* store.append([pendingOf(event, at)]);
          }),
        recordMany: (events) =>
          Effect.gen(function* () {
            const at = yield* Clock.currentTimeMillis;
            const occurrences = events.map((event) => [occurrenceOf(event, at), event] as const);
            const counted = yield* repository
              .recordMany(occurrences.map(([occurrence]) => occurrence))
              .pipe(
                Effect.map((stored) => countedEvents(occurrences, stored)),
                Effect.catchCause(() =>
                  Effect.as(Effect.logWarning("metrics not recorded"), events),
                ),
              );
            // Basin gets every event, the ones D1 counted before too: a phone resends a batch
            // whose answer it never got (the app went to the background and the request was
            // cancelled after D1's write, before Basin's), and Basin counts each id once.
            yield* store.append(events.map((event) => pendingOf(event, at)));
            return counted;
          }),
        recordDetail: (name, detail) =>
          Effect.gen(function* () {
            const at = yield* Clock.currentTimeMillis;
            yield* repository
              .recordDetail({ name, detail, at })
              .pipe(Effect.catchCause(() => Effect.logWarning("metric detail not recorded")));
            yield* store.append([{ name, detail, at }]);
          }),
        recordInstall: (report, client) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) =>
              repository.recordInstall({
                installId: report.installId,
                day: utcDay(at),
                at,
                referrer: report.referrer,
                campaign: report.campaign ?? null,
                storefront: report.storefront ?? null,
                appVersion: client.appVersion,
                os: client.os,
              }),
            ),
            Effect.catchCause(() => Effect.logWarning("install not recorded")),
          ),
      });
    }),
  );

  /** Records nothing. For tests and for a Worker without a database. */
  static readonly silent = Layer.succeed(Metrics, {
    record: () => Effect.void,
    recordMany: (events) => Effect.succeed(events),
    recordDetail: () => Effect.void,
    recordInstall: () => Effect.void,
  });
}
