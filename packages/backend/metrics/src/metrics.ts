import { Clock, Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { MetricEventName } from "@billet/contracts-domain/metrics";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { InstallReport } from "@billet/contracts-http-api/installs";
import { EventStore, type PendingEvent } from "./event-store.ts";
import { InstallRepository } from "./install-repository.ts";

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
  /** The app's `ClientEventId`: a retried report carries the same one, and queries count it once. */
  readonly eventId?: string | undefined;
  /**
   * For what the server records: events with the same key count once, however often a retry or
   * the partner's call records them again. It names the round or match, never a person.
   */
  readonly onceKey?: string | undefined;
}

const pendingOf = (
  { userId, pairId, name, detail, value, client, eventId, onceKey }: MetricEvent,
  at: number,
): PendingEvent => ({ userId, pairId, name, detail, value, client, eventId, onceKey, at });

/**
 * Events go to Basin (`EventStore`); installs' first launches to D1. Nothing here fails: a lost
 * write is logged with a fixed label and the request carries on.
 */
export class Metrics extends Context.Service<
  Metrics,
  {
    readonly record: (event: MetricEvent) => Effect.Effect<void>;
    /** `record` of each, at one moment and in one send. */
    readonly recordMany: (events: ReadonlyArray<MetricEvent>) => Effect.Effect<void>;
    /** An event with no person behind it, such as a browser loading an invite page. */
    readonly recordDetail: (name: MetricEventName, detail: string) => Effect.Effect<void>;
    /** An install's first launch (`AppFirstLaunched`), kept once per install id. */
    readonly recordInstall: (
      report: InstallReport,
      client: { readonly appVersion: string; readonly os: string },
    ) => Effect.Effect<void>;
  }
>()("@billet/backend-metrics/Metrics") {
  static readonly layer: Layer.Layer<Metrics, never, InstallRepository | EventStore> = Layer.effect(
    Metrics,
    Effect.gen(function* () {
      const installs = yield* InstallRepository;
      const store = yield* EventStore;
      const recordMany = (events: ReadonlyArray<MetricEvent>) =>
        Clock.currentTimeMillis.pipe(
          Effect.flatMap((at) => store.append(events.map((event) => pendingOf(event, at)))),
        );
      return Metrics.of({
        record: (event) => recordMany([event]),
        recordMany,
        recordDetail: (name, detail) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) => store.append([{ name, detail, at }])),
          ),
        recordInstall: (report, client) =>
          Clock.currentTimeMillis.pipe(
            Effect.flatMap((at) =>
              installs.recordInstall({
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
    recordMany: () => Effect.void,
    recordDetail: () => Effect.void,
    recordInstall: () => Effect.void,
  });
}
