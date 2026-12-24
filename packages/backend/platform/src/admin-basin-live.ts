import { Effect, Layer } from "effect";
import { Digest } from "effect/crypto";
import { AdminData, type AdminUnavailable } from "@billet/backend-admin/admin-data";
import {
  type BasinDetailRow,
  type BasinPersonRow,
  basinPageSize,
  detailRowsOf,
  detailRowsSql,
  personRowsOf,
  personRowsSql,
} from "@billet/backend-admin/basin-events";
import { pairHashOf } from "@billet/backend-metrics/analytics";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { AdminDataLive } from "./admin-data-live.ts";
import { backfillDone } from "./analytics-backfill.ts";
import type { WorkerEnv } from "./worker-env.ts";

interface BasinSource {
  readonly accountId: string;
  readonly bucket: string;
  readonly token: string;
}

/** A safety stop, so a mistake cannot page forever: 50 pages are 500,000 rows. */
const maxPages = 50;

const sourceOf = (env: WorkerEnv): BasinSource | undefined =>
  env.ANALYTICS_ACCOUNT_ID && env.BASIN_BUCKET && env.BASIN_SQL_TOKEN
    ? { accountId: env.ANALYTICS_ACCOUNT_ID, bucket: env.BASIN_BUCKET, token: env.BASIN_SQL_TOKEN }
    : undefined;

interface BasinAnswer {
  readonly success: boolean;
  readonly result: { readonly rows: ReadonlyArray<Record<string, unknown>> } | null;
}

/** The reason is a status code only: a response body can echo the query. */
const query = (source: BasinSource, sql: string) =>
  Effect.tryPromise(async () => {
    const response = await fetch(
      `https://api.sql.cloudflarestorage.com/api/v1/accounts/${source.accountId}` +
        `/basin-sql/query/${source.bucket}`,
      {
        method: "POST",
        headers: {
          authorization: `Bearer ${source.token}`,
          "content-type": "application/json",
        },
        body: JSON.stringify({ query: sql }),
      },
    );
    if (!response.ok) throw new Error(`basin sql answered ${response.status}`);
    const answer = (await response.json()) as BasinAnswer;
    if (!answer.success || answer.result === null) throw new Error("basin sql failed");
    return answer.result.rows;
  });

/** Every page of a keyed query, in key order. */
const allPages = <Row>(source: BasinSource, sqlAfter: (after: string) => string) =>
  Effect.gen(function* () {
    const rows: Array<Row> = [];
    let after = "";
    for (let page = 0; page < maxPages; page++) {
      const answer = yield* query(source, sqlAfter(after));
      rows.push(...(answer as ReadonlyArray<Row>));
      const last = answer.at(-1);
      if (answer.length < basinPageSize || last === undefined) return rows;
      after = String(last["k"]);
    }
    return rows;
  });

/** Pair hash → pair id, for every pair the directory still knows. */
const pairIdsByRef = (db: D1Database) =>
  Effect.gen(function* () {
    const { results } = yield* Effect.tryPromise(() =>
      db
        .prepare("SELECT pair_id FROM pair_members UNION SELECT pair_id FROM pair_flags")
        .all<{ pair_id: string }>(),
    );
    const entries = yield* Effect.forEach(results, ({ pair_id }) =>
      pairHashOf(pair_id as PairId).pipe(Effect.map((hash) => [hash, pair_id] as const)),
    );
    return new Map(entries);
  }).pipe(Effect.provide(Digest.layerWebCrypto));

/**
 * While D1 still counts (until the tables are dropped), a Basin failure falls back to D1's rows
 * with one fixed log line: an error can quote the query.
 */
const fallBack = <A>(what: string, d1: Effect.Effect<A, AdminUnavailable>) =>
  Effect.logWarning("admin: basin sql unavailable, reading d1", what).pipe(Effect.andThen(d1));

/**
 * `AdminData` with its events and details read from Basin SQL, once the copy of D1 into Basin is
 * done (before that Basin lacks the old days). Without the token, or before then, D1 answers.
 */
export const AdminDataBasinLive = (env: WorkerEnv): Layer.Layer<AdminData> =>
  Layer.effect(
    AdminData,
    Effect.gen(function* () {
      const d1 = yield* AdminData;
      const source = sourceOf(env);
      if (source === undefined) return d1;
      const ready = yield* Effect.tryPromise(() => backfillDone(env.DB)).pipe(
        Effect.orElseSucceed(() => false),
      );
      if (!ready) return d1;
      return AdminData.of({
        ...d1,
        events: Effect.gen(function* () {
          const pairs = yield* pairIdsByRef(env.DB);
          const rows = yield* allPages<BasinPersonRow>(source, personRowsSql);
          return personRowsOf(rows, (ref) => pairs.get(ref) ?? ref);
        }).pipe(Effect.catch(() => fallBack("events", d1.events))),
        details: allPages<BasinDetailRow>(source, detailRowsSql).pipe(
          Effect.map(detailRowsOf),
          Effect.catch(() => fallBack("details", d1.details)),
        ),
      });
    }),
  ).pipe(Layer.provide(AdminDataLive(env.DB)));
