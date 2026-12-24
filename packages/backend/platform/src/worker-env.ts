import type { DemoRoom } from "./demo-room-durable-object.ts";
import type { PairRoom } from "./pair-room-durable-object.ts";

/** A Basin Pipelines stream binding: rows are checked against the stream's schema later. */
export interface EventStream {
  send(records: ReadonlyArray<object>): Promise<void>;
}

// The bindings of the `Api` Worker. Keep in step with `env` in the root alchemy.run.ts.
export interface WorkerEnv {
  /** Basin's `events` stream (docs/analytics.md#basin). Absent: events are counted in D1 only. */
  readonly EVENT_STREAM?: EventStream;
  /** The R2 bucket that holds the Basin catalog, for Basin SQL's query path. */
  readonly BASIN_BUCKET?: string;
  /** A Basin SQL read token. Absent: the admin reads events from D1. */
  readonly BASIN_SQL_TOKEN?: string;
  /** D1 directory: users, devices, invites and the pair lookup. */
  readonly DB: D1Database;
  /** Private R2 bucket for note images. Never served without an authorisation check. */
  readonly MEDIA: R2Bucket;
  /**
   * Accepted app events, no content or ids but a pair hash. Absent: events are counted in D1 only.
   */
  readonly EVENTS?: AnalyticsEngineDataset;
  /**
   * `dev` or `prod`. Picks credited App Store environments; only `dev` serves the payment extras.
   */
  readonly STAGE?: string;
  /** The stack name (`billet`, `ourio`): the service on `/` and the events dataset's prefix. */
  readonly STACK?: string;
  readonly PAIR_ROOM: DurableObjectNamespace<PairRoom>;
  /**
   * The Access app on `/admin`: `<team>.cloudflareaccess.com` and AUD tag. Missing: all refused.
   */
  readonly ACCESS_TEAM_DOMAIN?: string;
  readonly ACCESS_AUD?: string;
  /** The AUD tag of the Access application for agents' service tokens (`/admin/api/agent`). */
  readonly ACCESS_AGENT_AUD?: string;
  /** The Cloudflare account in Basin SQL's query path. Bound with `BASIN_SQL_TOKEN`. */
  readonly ANALYTICS_ACCOUNT_ID?: string;
  /**
   * Service status, outside D1 so it works while D1 is down. Absent: normal status, unchangeable.
   */
  readonly STATUS?: KVNamespace;
  /** APNs auth key (PEM) and key id, for the demo's alerts and room lanes. Absent: no pushes. */
  readonly APNS_KEY?: string;
  readonly APNS_KEY_ID?: string;
  /** `on` adds the drawing Live Activity lane. Absent or anything else: off. */
  readonly LIVE_ACTIVITY_PUSH?: string;
  /**
   * Revokes a deleting user's Apple token. Absent or empty: deletion still deletes, and logs it.
   */
  readonly APPLE_SIGN_IN_KEY?: string;
  readonly APPLE_SIGN_IN_KEY_ID?: string;
  /** TMDB's answers, for the To watch list's search and cards. Absent: kept for one request only. */
  readonly TITLES?: KVNamespace;
  /** TMDB read token. Absent or empty: `prod` answers 503, other stages a few built-in titles. */
  readonly TMDB_TOKEN?: string;
  /** The public site a web flow's checkout leads back to. Absent: `https://ourio.app`. */
  readonly FLOWS_SITE_ORIGIN?: string;
  /** Sentry's DSN for crash reports (crash-reports.ts). Absent or empty: no crash reports. */
  readonly SENTRY_WORKER_DSN?: string;
  /** The commit the bundle was built from; its source maps are uploaded under it. */
  readonly SENTRY_RELEASE?: string;
  /** Temporary demo rooms. Bound on the dev stage only. */
  readonly DEMO_ROOM?: DurableObjectNamespace<DemoRoom>;
}
