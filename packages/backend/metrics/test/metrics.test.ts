import { EventStore, type PendingEvent } from "../src/event-store.ts";
import { Effect, Layer, Schema } from "effect";
import { TestClock } from "effect/testing";
import { describe, expect, it } from "vitest";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Metrics, utcDay } from "../src/metrics.ts";
import { MetricsRepository } from "../src/metrics-repository.ts";
import { MetricsUnavailable } from "../src/metrics-error.ts";
import { makeInMemoryMetricsRepository } from "./in-memory-metrics-repository.ts";

const ana = Schema.decodeSync(UserId)("user-a");
const pair = Schema.decodeSync(PairId)("pair-1");

describe("utcDay", () => {
  it("cuts the day at UTC midnight", () => {
    expect(utcDay(Date.UTC(2026, 10, 2, 23, 59, 59, 999))).toBe("2026-11-02");
    expect(utcDay(Date.UTC(2026, 10, 3, 0, 0, 0, 0))).toBe("2026-11-03");
  });
});

describe("Metrics", () => {
  it("records the person, the pair, the name and the clock's time, and nothing else", async () => {
    const { repository, rows } = makeInMemoryMetricsRepository();
    await Effect.runPromise(
      Effect.gen(function* () {
        yield* TestClock.adjust(Date.UTC(2026, 10, 2, 9));
        const metrics = yield* Metrics;
        yield* metrics.record({ userId: ana, pairId: pair, name: "NoteSent" });
      }).pipe(
        Effect.provide(
          Metrics.layer.pipe(
            Layer.provide(EventStore.silent),
            Layer.provide(Layer.succeed(MetricsRepository, repository)),
          ),
        ),
        Effect.provide(TestClock.layer()),
      ),
    );
    expect([...rows.values()]).toEqual([
      {
        pairId: "pair-1",
        userId: "user-a",
        name: "NoteSent",
        day: "2026-11-02",
        count: 1,
        firstAt: Date.UTC(2026, 10, 2, 9),
        lastAt: Date.UTC(2026, 10, 2, 9),
        // The server recorded it, so there is no build or system.
        appVersion: null,
        os: null,
      },
    ]);
  });

  it("sends Basin every event, an id D1 counted before too, since Basin counts each id once", async () => {
    const { repository } = makeInMemoryMetricsRepository();
    const appended: Array<PendingEvent> = [];
    const store = Layer.succeed(EventStore, {
      append: (events) => Effect.sync(() => void appended.push(...events)),
    });
    const client = { appVersion: "1.1+2", os: "iOS 26.1" };
    await Effect.runPromise(
      Effect.gen(function* () {
        const metrics = yield* Metrics;
        yield* metrics.recordMany([{ userId: ana, name: "CatPetted", client, eventId: "e-1" }]);
        yield* metrics.recordMany([
          { userId: ana, name: "CatPetted", client, eventId: "e-1" },
          { userId: ana, name: "CatFed", detail: "treat", client, eventId: "e-2" },
        ]);
        yield* metrics.recordDetail("InviteLinkOpened", "web");
      }).pipe(
        Effect.provide(
          Metrics.layer.pipe(
            Layer.provide(store),
            Layer.provide(Layer.succeed(MetricsRepository, repository)),
          ),
        ),
      ),
    );
    expect(appended.map(({ eventId, name, userId }) => [eventId, name, userId])).toEqual([
      ["e-1", "CatPetted", "user-a"],
      ["e-1", "CatPetted", "user-a"],
      ["e-2", "CatFed", "user-a"],
      [undefined, "InviteLinkOpened", undefined],
    ]);
  });

  it("records an empty pair before pairing", async () => {
    const { repository, rows } = makeInMemoryMetricsRepository();
    await Effect.runPromise(
      Effect.gen(function* () {
        yield* (yield* Metrics).record({ userId: ana, name: "InviteCreated" });
      }).pipe(
        Effect.provide(
          Metrics.layer.pipe(
            Layer.provide(EventStore.silent),
            Layer.provide(Layer.succeed(MetricsRepository, repository)),
          ),
        ),
      ),
    );
    expect([...rows.values()][0]?.pairId).toBe("");
  });

  it("never fails the caller, whether storage fails or dies", async () => {
    const failing = Layer.succeed(MetricsRepository, {
      record: () => Effect.fail(new MetricsUnavailable({ reason: "directory-unavailable" })),
      recordMany: () => Effect.fail(new MetricsUnavailable({ reason: "directory-unavailable" })),
      recordDetail: () => Effect.fail(new MetricsUnavailable({ reason: "directory-unavailable" })),
      recordInstall: () => Effect.fail(new MetricsUnavailable({ reason: "directory-unavailable" })),
      installs: Effect.succeed([]),
      all: Effect.succeed([]),
      details: Effect.succeed([]),
    });
    const dying = Layer.succeed(MetricsRepository, {
      record: () => Effect.die("storage is on fire: user-a pair-1"),
      recordMany: () => Effect.die("storage is on fire: user-a pair-1"),
      recordDetail: () => Effect.die("storage is on fire"),
      recordInstall: () => Effect.die("storage is on fire"),
      installs: Effect.succeed([]),
      all: Effect.succeed([]),
      details: Effect.succeed([]),
    });
    for (const repository of [failing, dying]) {
      await expect(
        Effect.runPromise(
          Effect.gen(function* () {
            const metrics = yield* Metrics;
            yield* metrics.record({ userId: ana, pairId: pair, name: "NoteSent" });
            const answered = yield* metrics.recordMany([
              { userId: ana, pairId: pair, name: "NoteSent" },
            ]);
            // Analytics Engine still gets what D1 could not keep.
            expect(answered).toHaveLength(1);
            yield* metrics.recordDetail("InviteLinkOpened", "web");
            yield* metrics.recordInstall(
              { installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90", referrer: "direct" },
              { appVersion: "1.1.0", os: "iOS 26.1" },
            );
            return "carried on";
          }).pipe(
            Effect.provide(
              Metrics.layer.pipe(Layer.provide(EventStore.silent), Layer.provide(repository)),
            ),
          ),
        ),
      ).resolves.toBe("carried on");
    }
  });
});
