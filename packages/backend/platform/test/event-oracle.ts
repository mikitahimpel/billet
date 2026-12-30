import { env } from "cloudflare:workers";
import { Effect, Schema } from "effect";
import { AdminUnavailable } from "@billet/backend-admin/admin-data";
import { makeSeed, seedEventStatements, seedStatements } from "@billet/backend-admin/seed-data";
import { MetricEventName } from "@billet/contracts-domain/metrics";
import type { EventReads } from "../src/admin-basin-live.ts";
import { resetDirectory } from "./directory-migrations.ts";

// The admin's builders are checked against hand-written SQL over the seed. The events live in
// Basin, so these tests keep their own copy of the row shapes the builders take (`pair_events` per
// person and day, `event_details` per detail and day) in the test's D1, apart from the directory.

const tables = [
  `CREATE TABLE IF NOT EXISTS pair_events (pair_id text NOT NULL, user_id text NOT NULL,
    name text NOT NULL, day text NOT NULL, count integer NOT NULL, first_at integer NOT NULL,
    last_at integer NOT NULL, app_version text, os text,
    PRIMARY KEY (pair_id, user_id, name, day))`,
  `CREATE TABLE IF NOT EXISTS event_details (name text NOT NULL, detail text NOT NULL,
    day text NOT NULL, count integer NOT NULL, total integer NOT NULL,
    PRIMARY KEY (name, detail, day))`,
  "DELETE FROM pair_events",
  "DELETE FROM event_details",
];

/** An empty directory with the seed in it, and the seed's events in the oracle's tables. */
export const seedWithEvents = async (seed: ReturnType<typeof makeSeed>) => {
  await resetDirectory();
  const statements = [...tables, ...seedStatements(seed), ...seedEventStatements(seed)];
  await env.DB.batch(statements.map((sql) => env.DB.prepare(sql)));
};

const decodeEvents = Schema.decodeUnknownEffect(
  Schema.Array(
    Schema.Struct({
      pairId: Schema.String,
      userId: Schema.String,
      name: MetricEventName,
      day: Schema.String,
      count: Schema.Int,
      firstAt: Schema.Int,
      lastAt: Schema.Int,
      appVersion: Schema.NullOr(Schema.String),
      os: Schema.NullOr(Schema.String),
    }),
  ),
);

const read = (sql: string) =>
  Effect.tryPromise(() => env.DB.prepare(sql).all()).pipe(
    Effect.map(({ results }) => results),
    Effect.mapError((cause) => new AdminUnavailable({ reason: "oracle", cause })),
  );

const quoted = (text: string) => `'${text.replaceAll("'", "''")}'`;

/**
 * A journey's rows from the per-day table: the day's first moment, and its last when the day had
 * more than one. The seed keeps no detail per person, so a filter on a detail matches nothing here.
 */
const journeyEventsOf = (names: ReadonlyArray<string>) =>
  read(
    `SELECT pair_id AS pairId, user_id AS userId, name, count, first_at AS firstAt,
       last_at AS lastAt, app_version AS appVersion, os FROM pair_events
     WHERE name IN (${names.map(quoted).join(", ")})`,
  ).pipe(
    Effect.map((rows) =>
      (rows as ReadonlyArray<Record<string, string | number | null>>).flatMap((row) => {
        const base = {
          name: String(row["name"]),
          detail: "",
          userId: String(row["userId"]),
          pairId: String(row["pairId"]),
          appVersion: String(row["appVersion"] ?? ""),
          os: String(row["os"] ?? ""),
          platform: "ios" as const,
          capped: false,
        };
        const first = { ...base, at: Number(row["firstAt"]) };
        const last = { ...base, at: Number(row["lastAt"]) };
        return Number(row["count"]) > 1 ? [first, last] : [first];
      }),
    ),
  );

/** What Basin answers the admin, read from the oracle's tables. */
export const oracleReads: EventReads = {
  journeyEvents: (query) => journeyEventsOf(query.names),
  events: read(
    `SELECT pair_id AS pairId, user_id AS userId, name, day, count, first_at AS firstAt,
       last_at AS lastAt, app_version AS appVersion, os FROM pair_events ORDER BY day`,
  ).pipe(
    Effect.flatMap(decodeEvents),
    Effect.mapError((cause) => new AdminUnavailable({ reason: "oracle", cause })),
  ),
  details: read("SELECT name, detail, day, count, total FROM event_details ORDER BY day").pipe(
    Effect.flatMap(
      Schema.decodeUnknownEffect(
        Schema.Array(
          Schema.Struct({
            name: Schema.String,
            detail: Schema.String,
            day: Schema.String,
            count: Schema.Int,
            total: Schema.Int,
          }),
        ),
      ),
    ),
    Effect.mapError((cause) => new AdminUnavailable({ reason: "oracle", cause })),
  ),
};
