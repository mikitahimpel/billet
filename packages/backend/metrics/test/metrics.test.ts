import { Effect, Layer, Schema } from "effect";
import { TestClock } from "effect/testing";
import { describe, expect, it } from "vitest";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { EventStore, type PendingEvent } from "../src/event-store.ts";
import { InstallRepository, type StoredInstall } from "../src/install-repository.ts";
import { MetricsUnavailable } from "../src/metrics-error.ts";
import { Metrics, utcDay } from "../src/metrics.ts";

const ana = Schema.decodeSync(UserId)("user-a");
const pair = Schema.decodeSync(PairId)("pair-1");

const recording = () => {
  const sent: Array<PendingEvent> = [];
  const installs: Array<StoredInstall> = [];
  const layer = Metrics.layer.pipe(
    Layer.provide(
      Layer.succeed(EventStore, {
        append: (events) => Effect.sync(() => void sent.push(...events)),
      }),
    ),
    Layer.provide(
      Layer.succeed(InstallRepository, {
        recordInstall: (install) => Effect.sync(() => void installs.push(install)),
        installs: Effect.sync(() => installs),
      }),
    ),
  );
  return { sent, installs, layer };
};

describe("utcDay", () => {
  it("cuts the day at UTC midnight", () => {
    expect(utcDay(Date.UTC(2026, 10, 2, 23, 59, 59, 999))).toBe("2026-11-02");
    expect(utcDay(Date.UTC(2026, 10, 3, 0, 0, 0, 0))).toBe("2026-11-03");
  });
});

describe("Metrics", () => {
  it("sends the person, the pair, the name and the clock's time to Basin", async () => {
    const { sent, layer } = recording();
    await Effect.runPromise(
      Effect.gen(function* () {
        yield* TestClock.adjust(Date.UTC(2026, 10, 2, 9));
        yield* (yield* Metrics).record({ userId: ana, pairId: pair, name: "NoteSent" });
      }).pipe(Effect.provide(layer), Effect.provide(TestClock.layer())),
    );
    expect(sent).toEqual([
      {
        userId: ana,
        pairId: pair,
        name: "NoteSent",
        detail: undefined,
        value: undefined,
        client: undefined,
        eventId: undefined,
        at: Date.UTC(2026, 10, 2, 9),
      },
    ]);
  });

  it("sends a batch at one moment, ids and all, and a detail with no person", async () => {
    const { sent, layer } = recording();
    const client = { appVersion: "1.1+2", os: "iOS 26.1" };
    await Effect.runPromise(
      Effect.gen(function* () {
        const metrics = yield* Metrics;
        yield* metrics.recordMany([
          { userId: ana, name: "CatPetted", client, eventId: "e-1" },
          { userId: ana, name: "CatFed", detail: "treat", client, eventId: "e-2" },
        ]);
        yield* metrics.recordDetail("InviteLinkOpened", "web");
      }).pipe(Effect.provide(layer)),
    );
    expect(sent.map(({ eventId, name, userId }) => [eventId, name, userId])).toEqual([
      ["e-1", "CatPetted", ana],
      ["e-2", "CatFed", ana],
      [undefined, "InviteLinkOpened", undefined],
    ]);
    expect(new Set(sent.slice(0, 2).map(({ at }) => at)).size).toBe(1);
  });

  it("keeps an install's first launch with the day it fell on", async () => {
    const { installs, layer } = recording();
    await Effect.runPromise(
      Effect.gen(function* () {
        yield* TestClock.adjust(Date.UTC(2026, 10, 2, 9));
        yield* (yield* Metrics).recordInstall(
          { installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90", referrer: "direct" },
          { appVersion: "1.1.0", os: "iOS 26.1" },
        );
      }).pipe(Effect.provide(layer), Effect.provide(TestClock.layer())),
    );
    expect(installs).toEqual([
      {
        installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90",
        day: "2026-11-02",
        at: Date.UTC(2026, 10, 2, 9),
        referrer: "direct",
        campaign: null,
        storefront: null,
        appVersion: "1.1.0",
        os: "iOS 26.1",
      },
    ]);
  });

  it("never fails the caller when installs can't be stored", async () => {
    const failing = Metrics.layer.pipe(
      Layer.provide(EventStore.silent),
      Layer.provide(
        Layer.succeed(InstallRepository, {
          recordInstall: () =>
            Effect.fail(new MetricsUnavailable({ reason: "directory-unavailable" })),
          installs: Effect.succeed([]),
        }),
      ),
    );
    const outcome = await Effect.runPromise(
      Effect.gen(function* () {
        yield* (yield* Metrics).recordInstall(
          { installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90", referrer: "direct" },
          { appVersion: "1.1.0", os: "iOS 26.1" },
        );
        return "carried on";
      }).pipe(Effect.provide(failing)),
    );
    expect(outcome).toBe("carried on");
  });
});
