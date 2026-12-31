import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterAll, describe, expect, it } from "vitest";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { DeviceId } from "@billet/contracts-domain/ids";
import type { PlayPlus } from "@billet/contracts-http-api/play";
import { clientHeaders, routes, type Route } from "@billet/contracts-http-api/routes";
import { CatRoutes } from "../src/cat-routes.ts";
import { CatService } from "../src/cat-service.ts";
import { PairGamesRoutes } from "../src/pair-games-routes.ts";
import { PairGamesService } from "../src/pair-games-service.ts";
import { PlayAccess } from "../src/play-access.ts";
import { PlayRoutes } from "../src/play-routes.ts";
import { PlayService } from "../src/play-service.ts";
import { StoryRoutes } from "../src/story-routes.ts";
import { StoryService } from "../src/story-service.ts";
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

/** One pair, ana and ben, served with the chest `open` or not and the pair's Plus as `plus`. */
const serve = (open: boolean, plus: PlayPlus) => {
  const world = makeWorld([[pair("pair-a"), user("ana"), user("ben")]]);
  const access = PlayAccess.fixed({ open, plus });
  return HttpRouter.toWebHandler(
    Layer.mergeAll(PlayRoutes, PairGamesRoutes, StoryRoutes, CatRoutes).pipe(
      Layer.provide(
        Layer.mergeAll(
          FakeAuth,
          PlayService.layer,
          PairGamesService.layer,
          StoryService.layer,
          CatService.layer,
        ).pipe(Layer.provide(access)),
      ),
      Layer.provide(world.layer),
    ),
    { disableLogger: true },
  );
};

const metered = serve(true, "offered");
const plus = serve(true, "active");
const closed = serve(true, "closed");
const off = serve(false, "offered");

afterAll(async () => {
  for (const server of [metered, plus, closed, off]) await server.dispose();
});

const caller =
  (server: ReturnType<typeof serve>) => async (name: string, route: Route, body?: unknown) => {
    const response = await server.handler(
      new Request(`http://billet.test${route.path}`, {
        method: route.method,
        headers: { authorization: `Bearer ${tokenOf(name)}`, [clientHeaders.appVersion]: "1.2" },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
      }),
    );
    return { status: response.status, json: (await response.json()) as unknown };
  };

const start = (id: string, round: string, game = "checkers") => ({
  game,
  round,
  id,
  kind: "start",
  args: [],
});
const accessOf = (json: unknown, game: string) =>
  (json as { games: ReadonlyArray<{ game: string; access: string }> }).games.find(
    (entry) => entry.game === game,
  )?.access;

// The cases of each world run in order.
describe("the chest's Plus games, metered", () => {
  const call = caller(metered);

  it("leave the first game of each free, then lock a new one for both", async () => {
    const before = await call("ana", routes.getPlay);
    expect(before.status).toBe(200);
    expect(before.json).toMatchObject({ plus: "offered" });
    expect(accessOf(before.json, "checkers")).toBe("freeGameLeft");

    expect((await call("ana", routes.movePairGame, start("c-1", "c-first"))).status).toBe(200);
    const step = { game: "checkers", round: "c-first", id: "c-2", kind: "place", args: [9, 13] };
    expect((await call("ben", routes.movePairGame, step)).status).toBe(200);

    const refused = await call("ben", routes.movePairGame, start("c-3", "c-second"));
    expect(refused).toEqual({ status: 403, json: { _tag: "InvalidRequest" } });
    expect(accessOf((await call("ben", routes.getPlay)).json, "checkers")).toBe("locked");
    expect(accessOf((await call("ben", routes.getPlay)).json, "sudoku")).toBe("freeGameLeft");
  });

  it("let the first case go in full and refuse a later one", async () => {
    const mark = (episode: string, ref: string) => ({ episode, kind: "found", ref });
    expect((await call("ana", routes.markStory, mark("fish-plush", "a-clue"))).status).toBe(200);
    expect((await call("ben", routes.markStory, mark("fish-plush", "b-clue"))).status).toBe(200);
    expect((await call("ben", routes.markStory, mark("red-thread", "a-clue"))).status).toBe(403);
    expect(accessOf((await call("ana", routes.getPlay)).json, "story")).toBe("locked");
  });

  it("let the first hide go, keep its retry, and refuse a second hide", async () => {
    const hide = (id: string) => ({ id, event: { _tag: "MouseHidden", spot: "basket" } });
    const firstHide = "0b0c1d2e-0000-4000-8000-000000000001";
    // No cat yet: the hide claims the free game, then the room has no cat to record it for.
    expect((await call("ana", routes.recordCatEvent, hide(firstHide))).status).toBe(404);
    expect((await call("ana", routes.recordCatEvent, hide(firstHide))).status).toBe(404);
    const second = hide("0b0c1d2e-0000-4000-8000-000000000002");
    expect((await call("ben", routes.recordCatEvent, second)).status).toBe(403);
    expect(accessOf((await call("ben", routes.getPlay)).json, "mischief")).toBe("locked");
  });
});

describe("the kitchen's Plus items", () => {
  type Kitchen = {
    readonly recipes: ReadonlyArray<{ readonly recipe: number; readonly access: string }>;
    readonly appliances: ReadonlyArray<{ readonly appliance: string; readonly access: string }>;
  };
  const kitchenOf = (json: unknown) => (json as { kitchen: Kitchen }).kitchen;

  it("are every recipe and appliance: recipes free, appliances for sale or brought by Plus", async () => {
    for (const [server, appliance] of [
      [metered, "buyable"],
      [plus, "plus"],
      [closed, "buyable"],
    ] as const) {
      const kitchen = kitchenOf((await caller(server)("ana", routes.getPlay)).json);
      expect(kitchen.recipes).toHaveLength(10);
      expect(new Set(kitchen.recipes.map((entry) => entry.access))).toEqual(new Set(["free"]));
      expect(kitchen.appliances.map((entry) => entry.appliance)).toEqual([
        "stove",
        "blender",
        "mixer",
        "oven",
      ]);
      expect(new Set(kitchen.appliances.map((entry) => entry.access))).toEqual(
        new Set([appliance]),
      );
    }
  });
});

describe("the chest's Plus games, open", () => {
  it("never lock under Plus", async () => {
    const call = caller(plus);
    await call("ana", routes.movePairGame, start("c-1", "c-first"));
    expect((await call("ana", routes.movePairGame, start("c-2", "c-second"))).status).toBe(200);
    expect(accessOf((await call("ana", routes.getPlay)).json, "checkers")).toBe("plus");
  });

  it("never lock while Plus can't be bought, and show no Plus access", async () => {
    const call = caller(closed);
    await call("ana", routes.movePairGame, start("c-1", "c-first"));
    expect((await call("ana", routes.movePairGame, start("c-2", "c-second"))).status).toBe(200);
    const view = await call("ana", routes.getPlay);
    expect(view.json).toMatchObject({ plus: "closed" });
    expect(
      new Set((view.json as { games: Array<{ access: string }> }).games.map((g) => g.access)),
    ).toEqual(new Set(["free"]));
  });

  it("never lock while the place is off, and answer 404 for it", async () => {
    const call = caller(off);
    await call("ana", routes.movePairGame, start("c-1", "c-first"));
    expect((await call("ana", routes.movePairGame, start("c-2", "c-second"))).status).toBe(200);
    expect((await call("ana", routes.getPlay)).status).toBe(404);
  });
});
