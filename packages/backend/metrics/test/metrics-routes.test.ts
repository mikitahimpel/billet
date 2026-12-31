import { Effect, Layer, Redacted, Schema } from "effect";
import { HttpRouter } from "effect/http";
import { afterAll, describe, expect, it } from "vitest";
import { AuthRejected, AuthUnavailable } from "@billet/backend-auth/auth-error";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { makeInMemoryPairingRepository } from "@billet/backend-pairing/test/in-memory-pairing-repository";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { maxEventsPerRequest } from "@billet/contracts-http-api/events";
import { clientHeaders, routes } from "@billet/contracts-http-api/routes";
import { EventStore, type PendingEvent } from "../src/event-store.ts";
import { InstallRepository } from "../src/install-repository.ts";
import { Metrics } from "../src/metrics.ts";
import { webEventsRoute } from "@billet/contracts-web-events/web-event";
import { MetricsRoutes } from "../src/metrics-routes.ts";
import { type WebEventRecord, WebEventStore } from "../src/web-event-store.ts";

describe("events route", () => {
  const tokenOf = (name: string) => name.padEnd(43, "x");
  const user = (name: string) => Schema.decodeSync(UserId)(tokenOf(name));
  const principal = (token: string): Principal => ({
    userId: Schema.decodeSync(UserId)(token),
    deviceId: Schema.decodeSync(DeviceId)(`device-${token}`),
    sessionHash: `hash-${token}`,
  });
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
        const raw = Redacted.value(token);
        if (raw.startsWith("rejected")) return Effect.fail(new AuthRejected({ reason: "fake" }));
        if (raw.startsWith("down")) return Effect.fail(new AuthUnavailable({ reason: "fake" }));
        return Effect.succeed(principal(raw));
      },
    }),
  );
  const pairs = makeInMemoryPairingRepository();
  const sent: Array<PendingEvent> = [];
  const RecordingStore = Layer.succeed(EventStore, {
    append: (events) => Effect.sync(() => void sent.push(...events)),
  });
  const webSent: Array<WebEventRecord> = [];
  const NoInstalls = Layer.succeed(InstallRepository, {
    recordInstall: () => Effect.void,
    installs: Effect.succeed([]),
  });
  const { handler, dispose } = HttpRouter.toWebHandler(
    MetricsRoutes.pipe(
      Layer.provide(
        Layer.mergeAll(
          FakeAuth,
          Metrics.layer.pipe(Layer.provide(RecordingStore), Layer.provide(NoInstalls)),
          Layer.succeed(PairingRepository, pairs.repository),
          Layer.succeed(WebEventStore, {
            append: (records) => Effect.sync(() => void webSent.push(...records)),
          }),
        ),
      ),
    ),
    { disableLogger: true },
  );
  afterAll(() => dispose());

  const post = (body: unknown, token?: string, extra: Record<string, string> = {}) =>
    handler(
      new Request(`http://billet.test${routes.reportEvents.path}`, {
        method: routes.reportEvents.method,
        headers: {
          "content-type": "application/json",
          ...(token === undefined ? {} : { authorization: `Bearer ${tokenOf(token)}` }),
          ...extra,
        },
        body: JSON.stringify(body),
      }),
    );
  const sentBy = (name: string) => sent.filter(({ userId }) => userId === user(name));

  it("needs a signed-in caller", async () => {
    expect((await post({ events: [] })).status).toBe(401);
    expect((await post({ events: [] }, "rejected-x")).status).toBe(401);
    expect(sent).toHaveLength(0);
  });

  it("sends the events for the caller, with no pair before pairing", async () => {
    const response = await post({ events: ["AppOpened", "WidgetAdded"] }, "ana");
    expect(response.status).toBe(204);
    expect(sentBy("ana").map(({ name, pairId }) => [name, pairId])).toEqual([
      ["AppOpened", undefined],
      ["WidgetAdded", undefined],
    ]);
  });

  it("files them under the caller's pair once paired", async () => {
    await Effect.runPromise(
      pairs.repository.saveInvite({
        codeHash: "h",
        ownerId: user("ben"),
        createdAt: 1,
        expiresAt: 10,
      }),
    );
    await Effect.runPromise(
      pairs.repository.claimInvite({
        codeHash: "h",
        claimerId: user("cal"),
        pairId: Schema.decodeSync(PairId)("pair-1"),
        now: 2,
      }),
    );
    await post({ events: ["OpeningWatched"] }, "cal");
    expect(sentBy("cal").map(({ pairId }) => pairId)).toEqual(["pair-1"]);
  });

  it("sends the build and system the request carries", async () => {
    await post({ events: ["CatPetted"] }, "dee", {
      [clientHeaders.appVersion]: "1.1.0+40",
      [clientHeaders.os]: "iOS 26.1",
    });
    expect(sentBy("dee")[0]?.client).toEqual({ appVersion: "1.1.0+40", os: "iOS 26.1" });
  });

  it.each([
    [
      "too many events",
      { events: Array.from({ length: maxEventsPerRequest + 1 }, () => "AppOpened") },
    ],
    ["no events field", {}],
    ["events that are not a list", { events: "AppOpened" }],
  ])("refuses %s", async (_, body) => {
    const before = sent.length;
    expect((await post(body, "ana")).status).toBe(400);
    expect(sent).toHaveLength(before);
  });

  it.each([
    ["a name the server records itself", "NoteSent"],
    ["an unknown name", "Anything"],
    ["an object with a name the server records itself", { name: "PairClaimed" }],
    ["a detail on a name that takes none", { name: "CatPetted", detail: "tabby" }],
    ["a missing detail where one is needed", { name: "CatChosen" }],
    ["a detail outside the closed list", { name: "NoteOpened", detail: "email" }],
    ["a session's seconds", { name: "SessionEnded", detail: "42s" }],
    ["a session with a value", { name: "SessionEnded", detail: "from-1m", value: 95 }],
    ["a session without its range", { name: "SessionEnded" }],
    ["a detail that is free text", { name: "CatChosen", detail: "my cat Tom" }],
    ["an over-long detail", { name: "CatChosen", detail: "a".repeat(41) }],
    ["a value on a name that takes none", { name: "CatChosen", detail: "tabby", value: 3 }],
    ["a negative price", { name: "ShopItemBought", detail: "lamp", value: -1 }],
    ["a fractional price", { name: "ShopItemBought", detail: "lamp", value: 1.5 }],
    ["an id that is not a UUID", { id: "my-name", name: "CatPetted" }],
  ])("skips %s and sends the rest of its batch", async (_, event) => {
    const caller = `skip-${Math.random().toString(36).slice(2, 8)}`;
    const response = await post({ events: [event, "MouseHidden"] }, caller);
    expect(response.status).toBe(204);
    expect(sentBy(caller).map(({ name }) => name)).toEqual(["MouseHidden"]);
  });

  it("passes each event's id on, so a retried batch counts once in the queries", async () => {
    const id = "1b4e28ba-2fa1-41d2-883f-0016d3cca427";
    const batch = { events: [{ id, name: "CatCalled" }] };
    await post(batch, "eve");
    await post(batch, "eve");
    expect(sentBy("eve").map(({ eventId }) => eventId)).toEqual([id, id]);
  });

  it.each(["under-1m", "from-1m", "from-3m", "from-10m"])(
    "takes a session of %s",
    async (detail) => {
      expect((await post({ events: [{ name: "SessionEnded", detail }] }, "ana")).status).toBe(204);
    },
  );

  it("sends a detail and a price with their event, and nothing else from the body", async () => {
    const response = await post(
      {
        events: [
          { name: "CatChosen", detail: "marmalade" },
          { name: "ShopItemBought", detail: "fairy-lights", value: 40 },
          { name: "CatPetted", note: "ignored" },
        ],
        text: "a love letter",
      },
      "dan",
    );
    expect(response.status).toBe(204);
    expect(sentBy("dan").map(({ name, detail, value }) => [name, detail, value])).toEqual([
      ["CatChosen", "marmalade", undefined],
      ["ShopItemBought", "fairy-lights", 40],
      ["CatPetted", undefined, undefined],
    ]);
    expect(JSON.stringify(sent)).not.toContain("ignored");
    expect(JSON.stringify(sent)).not.toContain("love letter");
  });

  describe("the site's events", () => {
    const postWeb = (body: unknown) =>
      handler(
        new Request(`http://billet.test${webEventsRoute.path}`, {
          method: webEventsRoute.method,
          headers: { "content-type": "application/json" },
          body: JSON.stringify(body),
        }),
      );

    it("takes them with no session and writes each row with the columns only", async () => {
      const view = {
        name: "WebPageViewed",
        path: "/faq/",
        referrer: "www.google.com",
        utmSource: "tiktok",
        device: "ios",
      };
      const response = await postWeb({ events: [view, { ...view, path: "no-slash" }] });
      expect(response.status).toBe(204);
      expect(webSent).toEqual([
        expect.objectContaining({
          name: "WebPageViewed",
          path: "/faq/",
          referrer: "www.google.com",
          utm_source: "tiktok",
          utm_medium: null,
          campaign: null,
          invite: null,
          device: "ios",
        }),
      ]);
    });

    it("refuses a batch over the limit", async () => {
      const view = { name: "WebPageViewed", path: "/", device: "ios" };
      const response = await postWeb({ events: Array.from({ length: 11 }, () => view) });
      expect(response.status).toBe(400);
    });
  });

  it("answers 204 for an empty list without sending anything", async () => {
    const before = sent.length;
    expect((await post({ events: [] }, "ana")).status).toBe(204);
    expect(sent).toHaveLength(before);
  });
});
