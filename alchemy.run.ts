// Alchemy v2 (beta), docs/alchemy.md. Physical names derive from the stack, the stage and the
// logical ids; the Worker's is set by hand so its address reads well. CLOUDFLARE_ACCOUNT_ID and
// CLOUDFLARE_API_TOKEN are read only by a real deploy; `alchemy dev` emulates every resource
// locally and needs no credentials.
import * as Cloudflare from "@alchemy.run/cloudflare";
import { providers as drizzleProviders } from "@alchemy.run/drizzle/Providers";
import { Schema } from "@alchemy.run/drizzle/Schema";
import { directorySchemaEntry, platformPackagePath } from "@billet/backend-platform/schema-entry";
import { apiWorkerName } from "@billet/backend-platform/service-names";
import * as Alchemy from "alchemy";
import * as Output from "alchemy/Output";
import * as State from "alchemy/State";
import * as Config from "effect/Config";
import * as Effect from "effect/Effect";
import * as FileSystem from "effect/FileSystem";
import * as HttpClient from "effect/http/HttpClient";
import * as Layer from "effect/Layer";
import * as Option from "effect/Option";
import * as Path from "effect/Path";
import * as Redacted from "effect/Redacted";
import * as D1State from "./alchemy-d1-state.ts";

// The stack name: the prefix of every physical name (the Worker `<stack>-api` on prod and
// `<stack>-api-<stage>` elsewhere, `<stack>-Database-<stage>-<hash>` and the like for the rest),
// and of the state database, and the `<stack>-api` the Worker answers on `/`. Every stage is `ourio`; ALCHEMY_STACK overrides it. A different name is a different stack:
// nothing of the other one is touched or recreated, so the `billet` resources dev once used are
// orphaned.
const stack = process.env["ALCHEMY_STACK"] || "ourio";
if (!/^[a-z][a-z0-9]*$/.test(stack)) {
  throw new Error(`ALCHEMY_STACK must be lowercase letters and digits, got "${stack}"`);
}

// A deploy applies the committed migrations, and generates and applies one for any table the schema
// entry no longer sees, drops included; the committed-migrations test reads the same entry and fails
// first. Import the subpaths above, not the package root: that pulls `@effect/sql-d1`, which needs
// effect 4.1, into this effect 4.0 process.
export const DirectorySchema = Schema("DirectorySchema", {
  schema: `./${platformPackagePath}/${directorySchemaEntry.schema}`,
  out: `./${platformPackagePath}/${directorySchemaEntry.out}`,
  dialect: "sqlite",
});

// The cross-couple directory.
export const Database = Effect.gen(function* () {
  const migrations = yield* DirectorySchema;
  return yield* Cloudflare.D1.Database("Database", { migrations });
});

// Note images. Private: no public access and no custom domain, so every read goes through the
// Worker and its authorisation checks.
export const Media = Cloudflare.R2.Bucket("Media");

// The service status (maintenance, minimum build, notice), apart from D1 so it can be switched on
// and served while the database is down. The admin panel writes it (docs/maintenance.md).
export const Status = Cloudflare.KV.Namespace("Status");

// TMDB's answers for the To watch list, kept up to a week (TMDB allows six months).
export const Titles = Cloudflare.KV.Namespace("Titles");

// Product events, one row per event (docs/analytics.md#basin). The stream checks each row against
// these columns; the sink writes them to the Iceberg table `analytics.events`, which Basin SQL reads.
// A stream's schema is fixed at creation: a new column is a new stream, sink and table.
const eventColumns: Cloudflare.Basin.StreamFieldsSchema = {
  fields: [
    { name: "id", type: "string", required: true },
    { name: "ts", type: "int64", required: true },
    { name: "day", type: "string", required: true },
    { name: "name", type: "string", required: true },
    { name: "detail", type: "string", required: false },
    { name: "value", type: "int64", required: false },
    { name: "analytics_id", type: "string", required: false },
    { name: "pair_ref", type: "string", required: false },
    { name: "app_version", type: "string", required: false },
    { name: "os", type: "string", required: false },
    { name: "source", type: "string", required: true },
    { name: "count", type: "int64", required: true },
  ],
};

// The site's visits and App Store taps (docs/web-analytics.md), one row per event, in their own
// table `analytics.web_events`: a web event has a page and campaign tags, the app's has a person.
// `invite` stays empty until an invite link's visit is counted.
const webEventColumns: Cloudflare.Basin.StreamFieldsSchema = {
  fields: [
    { name: "id", type: "string", required: true },
    { name: "ts", type: "int64", required: true },
    { name: "day", type: "string", required: true },
    { name: "name", type: "string", required: true },
    { name: "path", type: "string", required: true },
    { name: "place", type: "string", required: false },
    { name: "referrer", type: "string", required: false },
    { name: "utm_source", type: "string", required: false },
    { name: "utm_medium", type: "string", required: false },
    { name: "utm_campaign", type: "string", required: false },
    { name: "campaign", type: "string", required: false },
    { name: "invite", type: "string", required: false },
    { name: "country", type: "string", required: false },
    { name: "device", type: "string", required: true },
  ],
};

// Seconds a sink keeps a file open before Basin SQL can read its rows: the delay before an event
// shows in the admin. Short, since the event rate is low and compaction merges the small files.
const eventRollSeconds = 60;

// The catalog's maintenance, hourly. The sink commits a file a minute and each commit adds a manifest;
// without compaction and snapshot expiration they pile up until Basin SQL refuses every query (it
// reads at most 5,000 manifests; prod reached 9,009 by 2026-12-28). Both jobs run only once the
// catalog holds a maintenance credential: an R2 Admin Read & Write token, set once per bucket outside
// the deploy (docs/analytics.md#maintenance), so no deploy needs that token.
const maxSnapshotAge = "7d";
const minSnapshotsToKeep = 100;

// The bucket, its catalog, the stream, and the pipeline into the table. `catalogToken` is the
// sink's own token (R2 Storage and R2 Data Catalog, Edit), kept by Cloudflare in the sink.
const eventsLake = (catalogToken: Redacted.Redacted<string>) =>
  Effect.gen(function* () {
    const bucket = yield* Cloudflare.R2.Bucket("Analytics");
    const catalog = yield* Cloudflare.Basin.Catalog("AnalyticsCatalog", {
      bucket,
      compaction: { state: "enabled", targetSizeMb: "128" },
      snapshotExpiration: {
        state: "enabled",
        maxSnapshotAge,
        minSnapshotsToKeep,
      },
    });
    const stream = yield* Cloudflare.Basin.Stream("EventStream", {
      schema: eventColumns,
    });
    const sink = yield* Cloudflare.Basin.Sink("EventTable", {
      type: "basin_catalog",
      catalog,
      table: { namespace: "analytics", name: "events" },
      token: catalogToken,
      rollingPolicy: { intervalSeconds: eventRollSeconds },
    });
    yield* Cloudflare.Basin.Pipeline("EventPipeline", {
      sql: Output.interpolate`INSERT INTO ${sink.name} SELECT * FROM ${stream.name}`,
    });
    const webStream = yield* Cloudflare.Basin.Stream("WebEventStream", {
      schema: webEventColumns,
    });
    const webSink = yield* Cloudflare.Basin.Sink("WebEventTable", {
      type: "basin_catalog",
      catalog,
      table: { namespace: "analytics", name: "web_events" },
      token: catalogToken,
      rollingPolicy: { intervalSeconds: eventRollSeconds },
    });
    yield* Cloudflare.Basin.Pipeline("WebEventPipeline", {
      sql: Output.interpolate`INSERT INTO ${webSink.name} SELECT * FROM ${webStream.name}`,
    });
    return { bucket, stream, webStream };
  });

// A deployed stage (`dev` or `prod`) keeps its state in D1, so it survives CI runners and
// checkouts. `alchemy dev` keeps it in the gitignored `.alchemy/` folder.
const state = Layer.unwrap(
  Effect.gen(function* () {
    const local = yield* Alchemy.ALCHEMY_DEV;
    return local
      ? State.localState()
      : (D1State.d1State({ databaseName: `${stack}-alchemy-state` }) as Layer.Layer<
          State.State,
          never,
          HttpClient.HttpClient | FileSystem.FileSystem | Path.Path
        >);
  }).pipe(Effect.orDie),
);

export default Alchemy.Stack(
  stack,
  {
    providers: Layer.mergeAll(Cloudflare.providers(), drizzleProviders()),
    state,
  },
  Effect.gen(function* () {
    const stage = yield* Alchemy.Stage;
    const db = yield* Database;
    const media = yield* Media;
    const status = yield* Status;
    const titles = yield* Titles;
    // TMDB's API read access token. Without it `prod` serves no titles and every other stage
    // serves a few built-in ones, so local dev and tests need no key.
    const tmdbToken = yield* Config.option(Config.Redacted("TMDB_TOKEN"));
    // Basin, the one store of product events (docs/analytics.md#basin), made with the sink's
    // catalog token and read by the admin with BASIN_SQL_TOKEN. A deployed stage stops without
    // them, since it would record no events; local `alchemy dev` needs neither. The deploy token
    // also needs Pipelines and R2 Data Catalog, Edit.
    const catalogToken = yield* Config.option(Config.Redacted("BASIN_CATALOG_TOKEN"));
    const basinSqlToken = yield* Config.option(Config.Redacted("BASIN_SQL_TOKEN"));
    const deployed = stage === "dev" || stage === "prod";
    if (deployed && (Option.isNone(catalogToken) || Option.isNone(basinSqlToken))) {
      return yield* Effect.die(
        new Error(
          `Stage "${stage}" needs BASIN_CATALOG_TOKEN and BASIN_SQL_TOKEN in the environment ` +
            "(docs/alchemy.md). Run the deploy through pp with the stage's env file.",
        ),
      );
    }
    const lake = Option.isSome(catalogToken) ? yield* eventsLake(catalogToken.value) : undefined;

    // Workers Logs and traces (docs/observability.md). Head sampling keeps or drops a whole
    // request, its log lines and its trace together. Dev keeps every request; prod is planned at
    // 15% and can be changed for one deploy with API_SAMPLING_RATE (0 to 1).
    const samplingRate = yield* Config.Number("API_SAMPLING_RATE").pipe(
      Config.withDefault(stage === "dev" ? 1 : 0.15),
    );
    // The drawing Live Activity's push lane stays off until a deploy sets LIVE_ACTIVITY_PUSH=on.
    const liveActivityPush = yield* Config.String("LIVE_ACTIVITY_PUSH").pipe(
      Config.withDefault(""),
    );
    // The Worker's custom domain (`api.ourio.app`), a hostname in a zone of the same Cloudflare
    // account. Alchemy finds the zone from the hostname's parent labels and manages the DNS record
    // and the certificate; the token needs Workers Routes and DNS Edit on that zone. Empty leaves
    // the Worker on its workers.dev address and any domain attached by hand untouched.
    const apiDomain = yield* Config.String("API_DOMAIN").pipe(Config.withDefault(""));
    // Apple's push and Sign in with Apple keys are account-wide: `dev` and `prod` bind the same
    // four values, each from its own vault (.env.pass, .env.pass.release). Without them a deployed
    // Worker would send no pushes and could not revoke Apple tokens, so those two stages stop here
    // and name what is missing (names only, never a value). Local `alchemy dev` needs no keys.
    const apple = {
      APNS_KEY: yield* Config.option(Config.Redacted("APNS_KEY")),
      APNS_KEY_ID: yield* Config.option(Config.Redacted("APNS_KEY_ID")),
      APPLE_SIGN_IN_KEY: yield* Config.option(Config.Redacted("APPLE_SIGN_IN_KEY")),
      APPLE_SIGN_IN_KEY_ID: yield* Config.option(Config.Redacted("APPLE_SIGN_IN_KEY_ID")),
    };
    const missingApple = Object.entries(apple)
      .filter(([, value]) => Option.isNone(value))
      .map(([name]) => name);
    if ((stage === "dev" || stage === "prod") && missingApple.length > 0) {
      return yield* Effect.die(
        new Error(
          `Stage "${stage}" needs ${missingApple.join(", ")} in the environment. Run the deploy ` +
            "through pp with the stage's env file (.env.pass for dev, .env.pass.release for " +
            "prod); the vault item `Apple` must exist first (docs/alchemy.md).",
        ),
      );
    }
    // Crash reports (docs/observability.md#crash-reports). Without SENTRY_WORKER_DSN the Worker
    // reports nothing. SENTRY_RELEASE (the commit) tags its reports; after the deploy,
    // scripts/upload-worker-source-maps.sh uploads the bundle's maps under the same release. No
    // bundler plugin: Alchemy 2.0.0-beta.84 builds a redeploy from props stripped of functions, so a
    // plugin's hooks never run past the first deploy (alchemy-run/alchemy#3176).
    // GitHub Actions passes a secret that is not set as an empty string.
    const nonEmpty = Option.filter(
      (value: Redacted.Redacted<string>) => Redacted.value(value) !== "",
    );
    const sentryDsn = nonEmpty(yield* Config.option(Config.Redacted("SENTRY_WORKER_DSN")));
    const sentryRelease = yield* Config.String("SENTRY_RELEASE").pipe(Config.withDefault(""));
    const observability = {
      enabled: true,
      headSamplingRate: samplingRate,
      // Query strings can hold something personal; the Worker's own lines never carry them.
      redactQueryString: true,
      logs: { enabled: true, invocationLogs: true, headSamplingRate: samplingRate, persist: true },
      traces: { enabled: true, headSamplingRate: samplingRate, persist: true },
    };

    // Bindings must match packages/backend/platform/src/worker-env.ts. `PairRoom` is the class
    // exported by apps/api/src/worker.ts, one object per couple, SQLite-backed by default.
    //
    // The Durable Object classes name this Worker as their former host: a Worker whose name
    // changes is replaced by a new script, and without the declaration the namespaces, with every
    // room in them, would be created afresh on the new one. Alchemy then moves each namespace from
    // the old script instead. On a stage that has nothing to move the declaration is inert.
    const api = yield* Cloudflare.Worker("Api", {
      // Short and without Alchemy's random tail: prod answers on
      // `https://ourio-api.<account>.workers.dev`, dev on `ourio-api-dev`. A change of this name
      // replaces the Worker (see the Durable Objects above).
      name: apiWorkerName(stack, stage),
      main: "./apps/api/src/worker.ts",
      // Static files, such as the date cards' pictures under /art/. A path that matches a file is
      // served from the CDN without running the Worker; any other path reaches the Worker. Keep an
      // index.html out of it, or it would answer `/`. Cache rules are in public/_headers.
      assets: { directory: "./apps/api/public" },
      env: {
        DB: db,
        MEDIA: media,
        STATUS: status,
        TITLES: titles,
        ...(Option.isSome(tmdbToken) ? { TMDB_TOKEN: tmdbToken.value } : {}),
        ...(Option.isSome(sentryDsn) ? { SENTRY_WORKER_DSN: sentryDsn.value } : {}),
        SENTRY_RELEASE: sentryRelease,
        ...(lake === undefined
          ? {}
          : {
              EVENT_STREAM: lake.stream,
              WEB_EVENT_STREAM: lake.webStream,
              BASIN_BUCKET: lake.bucket.bucketName,
              ...(Option.isSome(basinSqlToken)
                ? {
                    BASIN_SQL_TOKEN: basinSqlToken.value,
                    ANALYTICS_ACCOUNT_ID: Config.String("CLOUDFLARE_ACCOUNT_ID"),
                  }
                : {}),
            }),
        // Shown in the admin panel's top bar, so the owner always sees which stage they change.
        // Payments read it too: only `dev` takes Xcode and mock purchases (docs/payments.md).
        STAGE: stage,
        // Names the service on `/`.
        STACK: stack,
        // The Access application in front of /admin (docs/admin.md): not secret, but kept out of
        // the public repo. Empty keeps the panel closed to everyone.
        ACCESS_TEAM_DOMAIN: Config.String("ACCESS_TEAM_DOMAIN").pipe(Config.withDefault("")),
        ACCESS_AUD: Config.String("ACCESS_AUD").pipe(Config.withDefault("")),
        // The Access application that lets agents' service tokens read /admin/api/agent. Empty
        // keeps the agent routes closed.
        ACCESS_AGENT_AUD: Config.String("ACCESS_AGENT_AUD").pipe(Config.withDefault("")),
        PAIR_ROOM: Cloudflare.DurableObject("PairRoom", { transferredFrom: "Api" }),
        LIVE_ACTIVITY_PUSH: liveActivityPush,
        // The Sign in with Apple key revokes a deleted account's Apple token.
        ...(Option.isSome(apple.APNS_KEY) ? { APNS_KEY: apple.APNS_KEY.value } : {}),
        ...(Option.isSome(apple.APNS_KEY_ID) ? { APNS_KEY_ID: apple.APNS_KEY_ID.value } : {}),
        ...(Option.isSome(apple.APPLE_SIGN_IN_KEY)
          ? { APPLE_SIGN_IN_KEY: apple.APPLE_SIGN_IN_KEY.value }
          : {}),
        ...(Option.isSome(apple.APPLE_SIGN_IN_KEY_ID)
          ? { APPLE_SIGN_IN_KEY_ID: apple.APPLE_SIGN_IN_KEY_ID.value }
          : {}),
        // Temporary demo rooms: bound on the dev stage only, so no other stage serves /demo.
        ...(stage === "dev"
          ? { DEMO_ROOM: Cloudflare.DurableObject("DemoRoom", { transferredFrom: "Api" }) }
          : {}),
      },
      observability,
      ...(apiDomain === "" ? {} : { domain: apiDomain }),
      dev: { host: "0.0.0.0", port: 8787 },
    });

    return { url: api.url };
  }),
);
