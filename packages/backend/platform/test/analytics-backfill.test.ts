import { env } from "cloudflare:workers";
import { Effect, Layer, Scope } from "effect";
import { beforeEach, describe, expect, it } from "vitest";
import type { EventRecord } from "@billet/backend-metrics/event-store";
import { EventStore } from "@billet/backend-metrics/event-store";
import { UserId } from "@billet/contracts-domain/ids";
import { Schema } from "effect";
import { backfillDone, runAnalyticsBackfill } from "../src/analytics-backfill.ts";
import { EventStoreLive } from "../src/event-store-live.ts";
import type { EventStream } from "../src/worker-env.ts";
import { resetDirectory } from "./directory-migrations.ts";

beforeEach(resetDirectory);

const recordingStream = () => {
  const sent: Array<EventRecord> = [];
  const stream: EventStream = {
    send: (records) => {
      sent.push(...(records as ReadonlyArray<EventRecord>));
      return Promise.resolve();
    },
  };
  return { sent, stream };
};

const day = (text: string) => Date.parse(`${text}T12:00:00Z`);

const seed = async () => {
  await env.DB.batch([
    env.DB.prepare("INSERT INTO users (id, created_at) VALUES ('ana', 0)"),
    env.DB.prepare(
      `INSERT INTO pair_events (pair_id, user_id, name, day, count, first_at, last_at, app_version, os)
       VALUES ('pair-1', 'ana', 'NoteSent', '2026-12-01', 3, ${day("2026-12-01")}, 0, '1.1+2', 'iOS 26.1'),
              ('', 'gone', 'AppOpened', '2026-12-02', 1, ${day("2026-12-02")}, 0, NULL, NULL),
              ('pair-1', 'ana', 'NoteSent', '2026-12-03', 1, ${day("2026-12-03")}, 0, NULL, NULL)`,
    ),
    env.DB.prepare(
      `INSERT INTO event_details (name, detail, day, count, total)
       VALUES ('ShopItemBought', 'hat', '2026-12-01', 2, 40)`,
    ),
  ]);
};

describe("runAnalyticsBackfill", () => {
  it("copies the days before its first day, then that day once it has ended", async () => {
    await seed();
    const { sent, stream } = recordingStream();

    await runAnalyticsBackfill(env.DB, stream, day("2026-12-03"));
    expect(sent.map(({ day: d, name, source }) => [d, name, source])).toEqual([
      ["2026-12-01", "NoteSent", "legacy"],
      ["2026-12-02", "AppOpened", "legacy"],
      ["2026-12-01", "ShopItemBought", "legacy"],
    ]);
    expect(await backfillDone(env.DB)).toBe(false);

    await runAnalyticsBackfill(env.DB, stream, day("2026-12-04"));
    expect(sent.at(-1)?.day).toBe("2026-12-03");
    expect(await backfillDone(env.DB)).toBe(true);

    const count = sent.length;
    await runAnalyticsBackfill(env.DB, stream, day("2026-12-05"));
    expect(sent).toHaveLength(count);
  });

  it("gives a person their analytics id, a deleted account none, and a detail no person", async () => {
    await seed();
    const { sent, stream } = recordingStream();
    await runAnalyticsBackfill(env.DB, stream, day("2026-12-04"));

    const user = await env.DB.prepare("SELECT analytics_id FROM users WHERE id = 'ana'").first<{
      analytics_id: string;
    }>();
    const [note, opened, , detail] = sent;
    expect(note).toMatchObject({ analytics_id: user?.analytics_id, count: 3, os: "iOS 26.1" });
    expect(note?.analytics_id).not.toBe("ana");
    expect(note?.pair_ref).toMatch(/^[0-9a-f]{16}$/);
    expect(opened).toMatchObject({ analytics_id: null, pair_ref: null });
    expect(detail).toMatchObject({ detail: "hat", value: 40, count: 2, analytics_id: null });
  });

  it("makes the same ids when it runs again from the start", async () => {
    await seed();
    const first = recordingStream();
    await runAnalyticsBackfill(env.DB, first.stream, day("2026-12-04"));
    await env.DB.prepare("DELETE FROM analytics_backfill").run();
    const second = recordingStream();
    await runAnalyticsBackfill(env.DB, second.stream, day("2026-12-04"));
    expect(second.sent.map(({ id }) => id)).toEqual(first.sent.map(({ id }) => id));
  });
});

describe("EventStoreLive", () => {
  it("sends the person's analytics id and the pair hash, never their ids", async () => {
    await env.DB.prepare("INSERT INTO users (id, created_at) VALUES ('ana', 0)").run();
    const { sent, stream } = recordingStream();
    await Effect.runPromise(
      Effect.gen(function* () {
        const context = yield* Layer.buildWithScope(
          EventStoreLive(stream, env.DB),
          yield* Scope.make(),
        );
        const store = context.mapUnsafe.get(EventStore.key) as EventStore["Service"];
        yield* store.append([
          {
            userId: Schema.decodeSync(UserId)("ana"),
            name: "CatPetted",
            client: { appVersion: "1.1+2", os: "iOS 26.1" },
            eventId: "event-1",
            at: day("2026-12-01"),
          },
          { name: "InviteLinkOpened", detail: "web", at: day("2026-12-01") },
        ]);
      }),
    );
    expect(sent[0]).toMatchObject({ id: "event-1", source: "app", count: 1, day: "2026-12-01" });
    expect(sent[0]?.analytics_id).toMatch(/^[0-9a-f-]{36}$/);
    expect(sent[1]).toMatchObject({ source: "server", analytics_id: null, detail: "web" });
    expect(JSON.stringify(sent)).not.toContain('"ana"');
  });
});
