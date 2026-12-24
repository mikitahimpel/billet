import { env } from "cloudflare:workers";
import { Effect, Layer, Scope } from "effect";
import { beforeAll, describe, expect, it } from "vitest";
import { AdminData } from "@billet/backend-admin/admin-data";
import { buildTrends } from "@billet/backend-admin/admin-trends";
import { makeSeed, seedStatements } from "@billet/backend-admin/seed-data";
import { AdminDataLive } from "../src/admin-data-live.ts";
import { resetDirectory } from "./directory-migrations.ts";
import { type TrendQuery } from "@billet/contracts-admin-api/trends";

const today = "2026-11-04";

const adminData = () =>
  Effect.runPromise(
    Effect.gen(function* () {
      const context = yield* Layer.buildWithScope(AdminDataLive(env.DB), yield* Scope.make());
      return context.mapUnsafe.get(AdminData.key) as AdminData["Service"];
    }),
  );

// The hand-checked query: per group and day (or Monday), the count, people, pairs, and the pairs
// or (before pairing) people behind it. A server-recorded row takes the person's build that day.
const trendSql = (query: TrendQuery) => {
  const start =
    query.interval === "week"
      ? "date(day, '-' || ((CAST(strftime('%w', day) AS INTEGER) + 6) % 7) || ' days')"
      : "day";
  const build = (column: "app_version" | "os") =>
    `COALESCE(e.${column}, (SELECT o.${column} FROM pair_events o WHERE o.user_id = e.user_id
       AND o.day = e.day AND o.${column} IS NOT NULL LIMIT 1), 'unknown')`;
  const group =
    query.split === "version"
      ? build("app_version")
      : query.split === "os"
        ? build("os")
        : query.split === "variant"
          ? `COALESCE((SELECT f.variant FROM pair_flags f WHERE f.pair_id = e.pair_id
               AND f.experiment_key = ?4), 'not in it')`
          : "'all'";
  return `SELECT ${group} AS grp, ${start} AS start,
      SUM(count) AS count, COUNT(DISTINCT user_id) AS people,
      COUNT(DISTINCT NULLIF(pair_id, '')) AS pairs,
      COUNT(DISTINCT CASE WHEN pair_id = '' THEN 'person:' || user_id ELSE pair_id END) AS units
    FROM pair_events e WHERE name = ?1 AND day >= ?2 AND day <= ?3
    GROUP BY grp, start`;
};

const queries: ReadonlyArray<TrendQuery> = [
  { event: "AppOpened", metric: "count", interval: "day", range: "30", split: "none" },
  { event: "NoteSent", metric: "people", interval: "week", range: "90", split: "version" },
  { event: "CatPetted", metric: "pairs", interval: "day", range: "30", split: "os" },
  {
    event: "NoteSent",
    metric: "perPair",
    interval: "week",
    range: "90",
    split: "variant",
    key: "home-layout",
  },
  { event: "InviteCreated", metric: "people", interval: "week", range: "180", split: "none" },
];

describe("trends against SQL, on the seed", () => {
  beforeAll(async () => {
    await resetDirectory();
    const statements = seedStatements(makeSeed({ today }), { eventBuild: true });
    await env.DB.batch(statements.map((sql) => env.DB.prepare(sql)));
  });

  it.each(queries)("matches the hand-written query: %j", async (query) => {
    const data = await adminData();
    const [events, flags] = await Effect.runPromise(Effect.all([data.events, data.assignments]));
    const trends = buildTrends(events, flags, today, query);
    const { results } = await env.DB.prepare(trendSql(query))
      .bind(
        query.event,
        trends.previousFrom,
        today,
        ...(query.key === undefined ? [] : [query.key]),
      )
      .all<{
        grp: string;
        start: string;
        count: number;
        people: number;
        pairs: number;
        units: number;
      }>();
    const expected = new Map(results.map((row) => [`${row.grp}|${row.start}`, row]));
    const valueOf = (row: (typeof results)[number] | undefined) => {
      if (row === undefined || row.units < 5) return null;
      if (query.metric === "perPair") return row.pairs < 5 ? null : row.count / row.pairs;
      return row[query.metric];
    };

    let compared = 0;
    for (const group of trends.groups) {
      for (const point of group.points) {
        expect(point.value).toBe(valueOf(expected.get(`${group.group}|${point.start}`)));
        if (point.value !== null) compared += 1;
      }
    }
    expect(compared).toBeGreaterThan(3);
    // Every group the query finds is shown (the seed has fewer than eight of each).
    expect(trends.groups.map(({ group }) => group).toSorted()).toEqual(
      [...new Set(results.map(({ grp }) => grp))].toSorted(),
    );
  });

  it("compares with the period before: each point's previous is the same point one period back", async () => {
    const data = await adminData();
    const [events, flags] = await Effect.runPromise(Effect.all([data.events, data.assignments]));
    const query = queries[0] as TrendQuery;
    const trends = buildTrends(events, flags, today, query);
    const { results } = await env.DB.prepare(trendSql(query))
      .bind(query.event, trends.previousFrom, today)
      .all<{ start: string; count: number; units: number }>();
    const byStart = new Map(results.map((row) => [row.start, row]));
    const first = trends.groups[0]?.points[0];
    const back = byStart.get(trends.previousFrom);
    expect(first?.start).toBe(trends.from);
    expect(first?.previous).toBe(back === undefined || back.units < 5 ? null : back.count);
  });
});
