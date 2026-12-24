import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterEach, describe, expect, it } from "vitest";
import { AuthRejected } from "@billet/backend-auth/auth-error";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { QuizCatalogResponse, QuizPackResponse } from "@billet/contracts-flows/quiz-api";
import { QuizAccess, type QuizPair } from "../src/quiz-access.ts";
import { QuizRoutes } from "../src/quiz-routes.ts";
import { QuizService } from "../src/quiz-service.ts";
import { inMemoryQuizRepository } from "./in-memory-quiz-repository.ts";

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

const pairs: ReadonlyMap<UserId, QuizPair> = new Map([
  [leo, { pairId, partnerId: mia }],
  [mia, { pairId, partnerId: leo }],
]);

let dispose: (() => Promise<void>) | undefined;
afterEach(() => dispose?.());

const serve = (open: boolean) => {
  const web = HttpRouter.toWebHandler(
    QuizRoutes.pipe(
      Layer.provide(Layer.mergeAll(FakeAuth, QuizService.layer)),
      Layer.provide(
        Layer.mergeAll(inMemoryQuizRepository(), QuizAccess.fixed({ pairs, open, plus: "active" })),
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

const answers = {
  evening: { _tag: "Single", option: "film" },
  tidy: { _tag: "Scale", value: 2 },
};

describe("quiz routes", () => {
  it("are a 404 while the quiz is closed, and a 401 without a session", async () => {
    const call = serve(false);
    expect((await call("GET", "/v1/quiz", "leo")).status).toBe(404);
    expect((await call("GET", "/v1/quiz", "nobody")).status).toBe(401);
  });

  it("list the packs, take answers and show both sides with the reading", async () => {
    const call = serve(true);
    const catalog = await call("GET", "/v1/quiz", "leo");
    expect(catalog.status).toBe(200);
    expect(catalog.headers.get("cache-control")).toBe("no-store");
    const [first] = Schema.decodeUnknownSync(QuizCatalogResponse)(await catalog.json()).packs;
    expect(first).toMatchObject({ slug: "couples", access: "free", mine: "none" });

    const request = { pack: "couples", version: first?.version, answers };
    expect((await call("POST", "/v1/quiz/answers", "leo", request)).status).toBe(200);
    const both = await call("POST", "/v1/quiz/answers", "mia", request);
    const view = Schema.decodeUnknownSync(QuizPackResponse)(await both.json());
    expect(view).toMatchObject({ locked: true, partner: "answered" });
    expect(view.sideBySide?.matched).toBe(2);
    expect(view.reading?.themes.length).toBeGreaterThan(0);

    expect((await call("POST", "/v1/quiz/answers", "leo", request)).status).toBe(409);
    expect((await call("POST", "/v1/quiz/restart", "leo", { pack: "couples" })).status).toBe(200);
    const fresh = await call("GET", "/v1/quiz/packs/couples", "mia");
    expect(Schema.decodeUnknownSync(QuizPackResponse)(await fresh.json()).mine).toBeNull();
  });

  it("answer 400 for answers that don't fit and 404 for an unknown pack", async () => {
    const call = serve(true);
    const wrong = {
      pack: "couples",
      version: 1,
      answers: { evening: { _tag: "Scale", value: 3 } },
    };
    expect((await call("POST", "/v1/quiz/answers", "leo", wrong)).status).toBe(400);
    expect((await call("GET", "/v1/quiz/packs/nope", "leo")).status).toBe(404);
  });
});
