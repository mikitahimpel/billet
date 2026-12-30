import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterEach, describe, expect, it } from "vitest";
import { AuthRejected } from "@billet/backend-auth/auth-error";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import type { RecapTally } from "@billet/backend-pair-room/recap";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { WeeklyRecapResponse } from "@billet/contracts-http-api/recap";
import { RecapAccess, type RecapPair, type RecapPlus } from "../src/recap-access.ts";
import { RecapRoutes } from "../src/recap-routes.ts";
import { RecapService } from "../src/recap-service.ts";
import { sampleTally } from "./samples.ts";

const user = Schema.decodeSync(UserId);
const leo = user("leo");
const mia = user("mia");
const pairId = Schema.decodeSync(PairId)("pair-1");
const decodeRecap = Schema.decodeUnknownSync(WeeklyRecapResponse);

/** `Bearer leo`, `Bearer mia` and `Bearer solo` sign in as those three; anything else is refused. */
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
      return ["leo", "mia", "solo"].includes(name)
        ? Effect.succeed({
            userId: user(name),
            deviceId: Schema.decodeSync(DeviceId)("device"),
            sessionHash: "hash",
          } satisfies Principal)
        : Effect.fail(new AuthRejected({ reason: "session-unknown" }));
    },
  }),
);

const pairs: ReadonlyMap<UserId, RecapPair> = new Map([
  [leo, { pairId, partnerId: mia }],
  [mia, { pairId, partnerId: leo }],
]);

let dispose: (() => Promise<void>) | undefined;
afterEach(() => dispose?.());

const serve = (options: {
  readonly open: boolean;
  readonly plus?: RecapPlus;
  readonly tally?: RecapTally | undefined;
}) => {
  const access = RecapAccess.fixed({
    pairs,
    open: options.open,
    plus: options.plus ?? "offered",
    tally: "tally" in options ? options.tally : sampleTally(),
    quizzes: 1,
  });
  const web = HttpRouter.toWebHandler(
    RecapRoutes.pipe(
      Layer.provide(Layer.mergeAll(FakeAuth, RecapService.layer)),
      Layer.provide(access),
    ),
    { disableLogger: true },
  );
  dispose = web.dispose;
  return (token: string) =>
    web.handler(
      new Request("http://billet.test/v1/recap", {
        headers: { authorization: `Bearer ${token}` },
      }),
    );
};

describe("GET /v1/recap", () => {
  it("is a 404 while closed, unpaired or before the room opens, and a 401 without a session", async () => {
    expect((await serve({ open: false })("leo")).status).toBe(404);
    expect((await serve({ open: true })("solo")).status).toBe(404);
    expect((await serve({ open: true, tally: undefined })("leo")).status).toBe(404);
    expect((await serve({ open: true })("nobody")).status).toBe(401);
  });

  it("gives the week's counts with the quizzes, and offers Plus without its insights", async () => {
    const response = await serve({ open: true })("mia");
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("no-store");
    const recap = decodeRecap(await response.json());
    expect(recap).toMatchObject({
      _tag: "Ready",
      week: { first: "2026-12-21", last: "2026-12-27" },
      counts: { drawings: 1, care: 4, quizzes: 1 },
      insights: { _tag: "Offered" },
    });
  });

  it("gives a pair with Plus its insights", async () => {
    const tally = sampleTally({ evenings: [0, 0, 0, 0, 3, 0, 0] });
    const recap = decodeRecap(
      await (await serve({ open: true, plus: "active", tally })("leo")).json(),
    );
    expect(recap).toMatchObject({
      insights: { _tag: "Active", lines: [{ _tag: "BusiestEvening", weekday: 5 }] },
    });
  });

  it("answers a quiet week as Quiet", async () => {
    const tally = sampleTally({ moments: 1 });
    const recap = decodeRecap(await (await serve({ open: true, tally })("leo")).json());
    expect(recap._tag).toBe("Quiet");
  });
});
