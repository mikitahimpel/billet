import { Context, type Effect, Schema } from "effect";
import { EpochMillis } from "@billet/contracts-domain/ids";
import { InstallReferrer } from "@billet/contracts-http-api/installs";
import type { MetricsUnavailable } from "./metrics-error.ts";

/** One install's first launch, as stored. No user, pair, device or address. */
export const StoredInstall = Schema.Struct({
  installId: Schema.String,
  day: Schema.String.check(Schema.isPattern(/^\d{4}-\d{2}-\d{2}$/)),
  at: EpochMillis,
  referrer: InstallReferrer,
  campaign: Schema.NullOr(Schema.String),
  storefront: Schema.NullOr(Schema.String),
  appVersion: Schema.String,
  os: Schema.String,
});
export type StoredInstall = typeof StoredInstall.Type;

/** `app_installs`. Failure is a defect for the caller to log: it must never fail a request. */
export class InstallRepository extends Context.Service<
  InstallRepository,
  {
    /** Keeps the first report of an install; a repeat of the same id changes nothing. */
    readonly recordInstall: (install: StoredInstall) => Effect.Effect<void, MetricsUnavailable>;
    /** Every install, oldest first, for tests. */
    readonly installs: Effect.Effect<ReadonlyArray<StoredInstall>, MetricsUnavailable>;
  }
>()("@billet/backend-metrics/InstallRepository") {}
