import { Clock, Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { InstallReport } from "@billet/contracts-http-api/installs";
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
 */
export class Metrics extends Context.Service<
  Metrics,
  {
    readonly record: (event: MetricEvent) => Effect.Effect<void>;
    /** `record` of each at one moment, in one storage round trip: all or none. Answers the ones
     * counted, leaving out an event whose id was counted before. When storage fails it answers
     * them all, so Analytics Engine still gets what D1 lost. */
    readonly recordMany: (
      events: ReadonlyArray<MetricEvent>,
    ) => Effect.Effect<ReadonlyArray<MetricEvent>>;
    /** Counts a detail with no person behind it, in `event_details` only. */
    readonly recordDetail: (name: MetricEventName, detail: string) => Effect.Effect<void>;
    /** An install's first launch (`AppFirstLaunched`), kept once per install id. */
    readonly recordInstall: (
      report: InstallReport,
      client: { readonly appVersion: string; readonly os: string },
    ) => Effect.Effect<void>;
  }
>()("@billet/backend-metrics/Metrics") {
  static readonly layer: Layer.Layer<Metrics, never, MetricsRepository> = Layer.effect(
    Metrics,
    Effect.gen(function* () {
      const repository = yield* MetricsRepository;
      return Metrics.of({
        record: ({ userId, pairId, name, detail, value, client }) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) =>
              repository.record({ pairId: pairId ?? "", userId, name, at, detail, value, client }),
            ),
            Effect.catchCause(() => Effect.logWarning("metric not recorded")),
          ),
        recordMany: (events) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) => {
              const occurrences = events.map((event) => [occurrenceOf(event, at), event] as const);
              return repository
                .recordMany(occurrences.map(([occurrence]) => occurrence))
                .pipe(Effect.map((counted) => countedEvents(occurrences, counted)));
            }),
            Effect.catchCause(() => Effect.as(Effect.logWarning("metrics not recorded"), events)),
          ),
        recordDetail: (name, detail) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) => repository.recordDetail({ name, detail, at })),
            Effect.catchCause(() => Effect.logWarning("metric detail not recorded")),
          ),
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
