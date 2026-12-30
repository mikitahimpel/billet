import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterAll, describe, expect, it } from "vitest";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { PairGamesResult } from "@billet/backend-pair-room/pair-games";
import { DeviceId } from "@billet/contracts-domain/ids";
import { PairGameRound } from "@billet/contracts-domain/pair-game";
import { PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import { routes, type Route } from "@billet/contracts-http-api/routes";
import { PairGamesRoutes } from "../src/pair-games-routes.ts";
import { PairGamesService } from "../src/pair-games-service.ts";
import { PairRooms } from "../src/pair-rooms.ts";
import { PlayAccess } from "../src/play-access.ts";
import { makeWorld, pair, user } from "./fake-world.ts";

const tokenOf = (name: string) => name.padEnd(43, "x");

const FakeAuth = Layer.succeed(
  AuthService,
  AuthService.of({
    issueChallenge: Effect.die("unused"),
    signInAnonymously: () => Effect.die("unused"),
    signInWithApple: () => Effect.die("unused"),
    linkApple: () => Effect.die("unused"),
    account: () => Effect.die("unused"),
    signOut: () => Effect.die("unused"),
    registerPushToken: () => Effect.die("unused"),
    forgetPushToken: () => Effect.die("unused"),
    authenticate: (token) =>
      Effect.succeed({
        userId: user(Redacted.value(token).replace(/x+$/, "")),
        deviceId: Schema.decodeSync(DeviceId)("device"),
        sessionHash: "hash",
      } satisfies Principal),
  }),
);

const world = makeWorld([[pair("pair-a"), user("ana"), user("ben")]]);

const serve = (rooms: Layer.Layer<PairingRepository | PairRooms | PlayAccess | Metrics>) =>
  HttpRouter.toWebHandler(
    PairGamesRoutes.pipe(
      Layer.provide(Layer.mergeAll(FakeAuth, PairGamesService.layer)),
      Layer.provide(rooms),
    ),
    { disableLogger: true },
  );

const live = serve(world.layer);
// A room whose every round is full, so the limit is reached without thousands of requests.
const full = serve(
  Layer.mergeAll(
    Metrics.silent,
    Layer.succeed(PairingRepository, world.repository),
    PlayAccess.fixed({ open: false, plus: "closed" }),
    Layer.succeed(PairRooms, {
      ...world.pairRooms,
      pairGames: () => Effect.succeed(PairGamesResult.cases.Refused.make({ reason: "Full" })),
    }),
  ),
);

afterAll(async () => {
  await live.dispose();
  await full.dispose();
});

const call = async (name: string, route: Route, body?: unknown, handler = live.handler) => {
  const response = await handler(
    new Request(`http://billet.test${route.path}`, {
      method: route.method,
      headers: { authorization: `Bearer ${tokenOf(name)}` },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    }),
  );
  return {
    status: response.status,
    cache: response.headers.get("cache-control"),
    json: response.status === 200 ? ((await response.json()) as unknown) : undefined,
  };
};

const view = (name: string) => call(name, routes.getPairGames);
const move = (
  name: string,
  kind: string,
  id: string,
  round = "s-e-3f2a9c01d4b7e6a0",
  args: ReadonlyArray<number> = [],
  game = "sudoku",
) => call(name, routes.movePairGame, { game, round, id, kind, args });
const parsedRound = (json: unknown) => Schema.decodeUnknownSync(PairGameRound)(json);
const parsedRounds = (json: unknown) => Schema.decodeUnknownSync(PairGamesResponse)(json);

// The cases run in order on one world.
describe("the pair games routes", () => {
  it("start a round, number each move, and keep a retry, out of caches", async () => {
    const started = await move("ana", "start", "a-1");
    expect(started).toMatchObject({ status: 200, cache: "no-store" });
    expect(parsedRound(started.json).moves).toMatchObject([{ n: 1, kind: "start" }]);
    await move("ben", "set", "b-1", "s-e-3f2a9c01d4b7e6a0", [4, 7]);
    const retried = parsedRound(
      (await move("ben", "set", "b-1", "s-e-3f2a9c01d4b7e6a0", [4, 7])).json,
    );
    expect(retried.moves.map((m) => [m.n, m.kind, m.args])).toEqual([
      [1, "start", []],
      [2, "set", [4, 7]],
    ]);
  });

  it("answer the room's round to a move for another, and list each game's current round", async () => {
    const stale = parsedRound((await move("ben", "set", "b-2", "s-e-other", [0, 1])).json);
    expect(stale.round).toBe("s-e-3f2a9c01d4b7e6a0");
    expect(stale.moves).toHaveLength(2);
    const none = parsedRound(
      (await move("ana", "place", "a-2", "w-1", [1, 2, 3, 0], "shelf")).json,
    );
    expect(none).toEqual({ game: "shelf", round: "w-1", moves: [] });
    await move("ben", "start", "b-3", "w-1", [], "shelf");
    const listed = parsedRounds((await view("ana")).json);
    expect(listed.rounds.map((round) => [round.game, round.moves.length])).toEqual([
      ["sudoku", 2],
      ["shelf", 1],
    ]);
  });

  it("refuse a malformed move, a stranger, and the move past the limit of a round", async () => {
    expect((await move("ana", "set", "Not An Id")).status).toBe(400);
    expect((await move("ana", "jump", "a-9")).status).toBe(400);
    expect((await move("ana", "set", "a-9", "s-e-3f2a9c01d4b7e6a0", [1, 2, 3, 4, 5])).status).toBe(
      400,
    );
    expect((await view("stranger")).status).toBe(404);
    const past = { game: "shelf", round: "w-1", id: "f-past", kind: "lift", args: [0] };
    expect((await call("ana", routes.movePairGame, past, full.handler)).status).toBe(400);
  });

  it("record a round's start under one key, however many times it is started", async () => {
    await move("ben", "start", "b-4");
    const starts = world.recorded.filter(({ name }) => name === "GameStarted");
    expect(starts.map(({ detail }) => detail)).toEqual(["sudoku", "shelf", "sudoku"]);
    expect(starts[2]?.onceKey).toBe(starts[0]?.onceKey);
    expect(starts[1]?.onceKey).not.toBe(starts[0]?.onceKey);
  });
});
