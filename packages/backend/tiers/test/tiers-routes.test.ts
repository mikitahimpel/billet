import { Effect, Layer, Redacted, Ref, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterEach, describe, expect, it } from "vitest";
import { AuthRejected } from "@billet/backend-auth/auth-error";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { PartnerPush } from "@billet/backend-modules/partner-push";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { TierLibrary } from "@billet/contracts-tiers/tier-library";
import { themeOf } from "@billet/contracts-tiers/tier-themes";
import { TierGame, TiersHome } from "@billet/contracts-tiers/tiers-api";
import { tiersContract } from "@billet/contracts-tiers/tiers-contract";
import { TiersAccess, type TiersPair } from "../src/tiers-access.ts";
import { TierGameIds } from "../src/tiers-ids.ts";
import { TiersRoutes } from "../src/tiers-routes.ts";
import { TiersService } from "../src/tiers-service.ts";
import { inMemoryTiersRepository, type TiersTables } from "./in-memory-tiers-repository.ts";

const user = Schema.decodeSync(UserId);
const leo = user("leo");
const mia = user("mia");
const pairId = Schema.decodeSync(PairId)("pair-1");

/** `Bearer leo` and `Bearer mia` sign in as those two; anything else is refused. */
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
    authenticate: (token) => {
      const name = Redacted.value(token);
      return name === "leo" || name === "mia"
        ? Effect.succeed({
            userId: user(name),
            deviceId: Schema.decodeSync(DeviceId)("device"),
            sessionHash: "hash",
          } satisfies Principal)
        : Effect.fail(new AuthRejected({ reason: "session-unknown" }));
    },
  }),
);

const pairs: ReadonlyMap<UserId, TiersPair> = new Map([
  [leo, { pairId, partnerId: mia }],
  [mia, { pairId, partnerId: leo }],
]);

let dispose: (() => Promise<void>) | undefined;
afterEach(() => dispose?.());

const serve = (open: boolean, plus: "offered" | "active" = "offered") => {
  const tables = Effect.runSync(Ref.make<TiersTables>({ games: [], lists: [], themes: [] }));
  const web = HttpRouter.toWebHandler(
    TiersRoutes.pipe(
      Layer.provide(Layer.mergeAll(FakeAuth, TiersService.layer)),
      Layer.provide(
        Layer.mergeAll(
          inMemoryTiersRepository(tables),
          TiersAccess.fixed({ pairs, open, plus }),
          TierGameIds.counting,
          PartnerPush.silent,
        ),
      ),
    ),
    { disableLogger: true },
  );
  dispose = web.dispose;
  return (method: string, path: string, token: string, body?: unknown) =>
    web.handler(
      new Request(`http://billet.test${path}`, {
        method,
        headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
      }),
    );
};

const ranking = Object.fromEntries(themeOf("dinners")!.cards.map(({ id }) => [id, "b"]));

describe("tier lists routes", () => {
  it("are a 404 while closed, and a 401 without a session", async () => {
    const call = serve(false);
    for (const route of Object.values(tiersContract.routes)) {
      const path = route.path.replace("*", "game-1");
      const body = route.method === "GET" ? undefined : {};
      expect((await call(route.method, path, "leo", body)).status).toBe(404);
    }
    expect((await call("GET", "/v1/tiers", "nobody")).status).toBe(401);
  });

  it("play a game through: start, two lists, the game side by side", async () => {
    const call = serve(true);
    const home = await call("GET", "/v1/tiers", "leo");
    expect(home.status).toBe(200);
    expect(home.headers.get("cache-control")).toBe("no-store");
    expect(Schema.decodeUnknownSync(TiersHome)(await home.json()).newGame).toBe("free");

    const started = await call("POST", "/v1/tiers/games", "leo", { theme: "dinners" });
    const game = Schema.decodeUnknownSync(TierGame)(await started.json());
    expect(
      (await call("POST", "/v1/tiers/lists", "leo", { game: game.id, ranking, guesses: [] }))
        .status,
    ).toBe(200);
    const opened = await call("POST", "/v1/tiers/lists", "mia", {
      game: game.id,
      ranking,
      guesses: [],
    });
    expect(Schema.decodeUnknownSync(TierGame)(await opened.json()).state).toBe("open");

    const read = await call("GET", `/v1/tiers/games/${game.id}`, "mia");
    expect(Schema.decodeUnknownSync(TierGame)(await read.json()).result?.sameRow).toHaveLength(12);
  });

  it("answer 403, 409, 400 and 404 as the contract says", async () => {
    const call = serve(true);
    expect((await call("POST", "/v1/tiers/games", "leo", { theme: "gifts" })).status).toBe(403);
    const started = await call("POST", "/v1/tiers/games", "leo", { theme: "dinners" });
    const { id } = Schema.decodeUnknownSync(TierGame)(await started.json());
    expect((await call("POST", "/v1/tiers/games", "mia", { theme: "chores" })).status).toBe(409);
    expect(
      (await call("POST", "/v1/tiers/lists", "leo", { game: id, ranking: {}, guesses: [] })).status,
    ).toBe(400);
    expect((await call("GET", "/v1/tiers/games/nope", "leo")).status).toBe(404);
    expect((await call("POST", "/v1/tiers/games", "leo", { theme: "nope" })).status).toBe(404);
  });

  it("serve the card library, and keep own themes and the shared list behind Plus", async () => {
    const offered = serve(true);
    const library = await offered("GET", "/v1/tiers/library", "leo");
    expect(library.status).toBe(200);
    expect(Schema.decodeUnknownSync(TierLibrary)(await library.json()).categories).toHaveLength(6);

    const theme = {
      id: null,
      title: "Brunch",
      emoji: "🥞",
      cards: ["eggs", "toast", "juice", "waffles"].map((id) => ({ id, word: id })),
      from: "library",
    };
    expect((await offered("POST", "/v1/tiers/themes", "leo", theme)).status).toBe(403);
    const tooFew = { ...theme, cards: theme.cards.slice(1) };
    expect((await offered("POST", "/v1/tiers/themes", "leo", tooFew)).status).toBe(400);

    const call = serve(true, "active");
    const made = await call("POST", "/v1/tiers/themes", "leo", theme);
    const own = Schema.decodeUnknownSync(TiersHome)(await made.json()).own ?? [];
    expect(own.map(({ title }) => title)).toEqual(["Brunch"]);
    const deleted = await call("POST", "/v1/tiers/themes/delete", "mia", { theme: own[0]!.id });
    expect(Schema.decodeUnknownSync(TiersHome)(await deleted.json()).own).toEqual([]);

    const started = await call("POST", "/v1/tiers/games", "leo", { theme: "dinners" });
    const { id } = Schema.decodeUnknownSync(TierGame)(await started.json());
    const together = { game: id, ranking, version: 0 };
    expect((await call("POST", "/v1/tiers/together", "leo", together)).status).toBe(409);
    for (const who of ["leo", "mia"]) {
      await call("POST", "/v1/tiers/lists", who, { game: id, ranking, guesses: [] });
    }
    const saved = await call("POST", "/v1/tiers/together", "mia", together);
    expect(Schema.decodeUnknownSync(TierGame)(await saved.json()).together?.version).toBe(1);
    expect((await call("POST", "/v1/tiers/together", "leo", together)).status).toBe(409);
  });
});
