import { Effect, Layer, Redacted, Schema } from "effect";
import { Digest, SecureRandom } from "effect/crypto";
import { HttpRouter } from "effect/http";
import { afterAll, describe, expect, it } from "vitest";
import { AuthRejected, AuthUnavailable } from "@billet/backend-auth/auth-error";
import { AuthService, type Principal } from "@billet/backend-auth/auth-service";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import { ClaimInviteResponse, CreateInviteResponse } from "@billet/contracts-http-api/invite";
import type { MoodCheckIn } from "@billet/contracts-domain/mood";
import { PairMoods } from "../src/pair-moods.ts";
import { PairProfileRepository } from "../src/pair-profile-repository.ts";
import { makeInMemoryPairProfileRepository } from "./in-memory-pair-profile-repository.ts";
import { PairingObserver } from "../src/pairing-observer.ts";
import { PairingRepository } from "../src/pairing-repository.ts";
import { PairingRoutes } from "../src/pairing-routes.ts";
import { PairingService } from "../src/pairing-service.ts";
import { PairingUnavailable } from "../src/pairing-error.ts";
import { makeInMemoryPairingRepository } from "./in-memory-pairing-repository.ts";

const tokenOf = (name: string) => name.padEnd(43, "x");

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

const setup = (
  repository: PairingRepository["Service"],
  moods: Layer.Layer<PairMoods> = PairMoods.none,
  profiles: PairProfileRepository["Service"] = makeInMemoryPairProfileRepository(),
) =>
  HttpRouter.toWebHandler(
    PairingRoutes.pipe(
      Layer.provide(Layer.mergeAll(FakeAuth, PairingService.layer)),
      Layer.provide(
        Layer.mergeAll(
          Layer.succeed(PairingRepository, repository),
          Layer.succeed(PairProfileRepository, profiles),
          PairingObserver.silent,
          moods,
          Digest.layerWebCrypto,
          SecureRandom.layerWebCrypto,
        ),
      ),
    ),
    { disableLogger: true },
  );

const request = (path: string, name: string, init: RequestInit = {}) =>
  new Request(`http://billet.test${path}`, {
    method: "POST",
    headers: { authorization: `Bearer ${tokenOf(name)}`, "content-type": "application/json" },
    ...init,
  });

describe("pairing routes", () => {
  // Ivy's phone has the Drawing widget; no one else's does.
  const drawingWidgets = new Set([Schema.decodeSync(UserId)(tokenOf("ivy"))]);
  const app = setup(
    makeInMemoryPairingRepository().repository,
    PairMoods.none,
    makeInMemoryPairProfileRepository(drawingWidgets),
  );
  const { handler } = app;
  afterAll(() => app.dispose());

  const invite = async (name: string) => {
    const response = await handler(request("/v1/invites", name));
    return { response, ...Schema.decodeUnknownSync(CreateInviteResponse)(await response.json()) };
  };

  const claim = (name: string, code: string) =>
    handler(request("/v1/invites/claim", name, { body: JSON.stringify({ code }) }));

  const unpair = (name: string) => handler(request("/v1/pair", name, { method: "DELETE" }));

  it("reports and blocks the partner, and keeps them from pairing again", async () => {
    const { code } = await invite("cora");
    expect((await claim("dan", code)).status).toBe(200);

    const report = (name: string, body: unknown) =>
      handler(request("/v1/pair/report", name, { body: JSON.stringify(body) }));
    expect((await report("dan", { reason: "spam", details: "again" })).status).toBe(204);
    expect((await report("dan", { reason: "bogus" })).status).toBe(400);
    expect((await handler(request("/v1/pair", "dan", { method: "GET" }))).status).toBe(200);

    expect((await handler(request("/v1/pair/block", "dan"))).status).toBe(204);
    expect((await handler(request("/v1/pair/block", "dan"))).status).toBe(404);
    expect((await report("dan", { reason: "spam" })).status).toBe(404);
    expect((await handler(request("/v1/pair", "cora", { method: "GET" }))).status).toBe(404);

    const again = await invite("cora");
    const byBlocker = await claim("dan", again.code);
    expect(byBlocker.status).toBe(404);
    expect(await byBlocker.json()).toEqual({ _tag: "InvalidInvite", reason: "blocked" });

    const theirs = await invite("dan");
    const byBlocked = await claim("cora", theirs.code);
    expect(await byBlocked.json()).toEqual({ _tag: "InvalidInvite", reason: "unknown" });

    const listed = await handler(request("/v1/blocks", "dan", { method: "GET" }));
    expect(listed.status).toBe(200);
    expect(listed.headers.get("cache-control")).toBe("no-store");
    expect(await listed.json()).toEqual({
      blocked: [{ userId: tokenOf("cora"), at: expect.any(Number) }],
    });
    const unblock = () =>
      handler(request(`/v1/blocks/${tokenOf("cora")}`, "dan", { method: "DELETE" }));
    expect((await unblock()).status).toBe(204);
    expect((await unblock()).status).toBe(204);
    expect((await claim("dan", again.code)).status).toBe(200);
  });

  it("runs the whole flow: invite, claim, unpair, invite again", async () => {
    const { response, code } = await invite("ana");
    expect(response.status).toBe(200);
    expect(response.headers.get("cache-control")).toBe("no-store");

    const claimed = await claim("ben", code);
    expect(claimed.status).toBe(200);
    Schema.decodeUnknownSync(ClaimInviteResponse)(await claimed.json());

    expect((await unpair("ben")).status).toBe(204);
    expect((await unpair("ben")).status).toBe(204);
    expect((await invite("ana")).response.status).toBe(200);
  });

  it("names the caller's pair and both members, the caller first, and 404 once it ends", async () => {
    const { code } = await invite("hal");
    const claimed = Schema.decodeUnknownSync(ClaimInviteResponse)(
      await (await claim("ivy", code)).json(),
    );
    const pair = (name: string) => handler(request("/v1/pair", name, { method: "GET" }));
    const seen = await pair("hal");
    expect(seen.status).toBe(200);
    expect(seen.headers.get("cache-control")).toBe("no-store");
    expect(await seen.json()).toEqual({
      pairId: claimed.pairId,
      members: [tokenOf("hal"), tokenOf("ivy")],
      moods: [],
      names: [],
      pairedAt: expect.any(Number),
      partnerHasDrawingWidget: true,
    });
    expect(await (await pair("ivy")).json()).toMatchObject({
      members: [tokenOf("ivy"), tokenOf("hal")],
      partnerHasDrawingWidget: false,
    });
    await unpair("hal");
    expect((await pair("ivy")).status).toBe(404);
  });

  it("keeps each partner's name and the pair's one day, for both to read", async () => {
    const put = (path: string, name: string, body: unknown) =>
      handler(request(path, name, { method: "PUT", body: JSON.stringify(body) }));
    const pair = async (name: string) =>
      (await handler(request("/v1/pair", name, { method: "GET" }))).json();
    const day = (name: string, body: unknown) => put("/v1/pair/together-since", name, body);

    expect((await put("/v1/me", "kit", { displayName: "Kit" })).status).toBe(204);
    expect((await day("kit", { day: "2025-02-14" })).status).toBe(404);
    const { code } = await invite("kit");
    await claim("lou", code);
    expect((await put("/v1/me", "lou", { displayName: "Lou" })).status).toBe(204);

    expect((await day("lou", { day: "2025-02-14", ifUnset: true })).status).toBe(204);
    expect((await day("kit", { day: "2024-01-01", ifUnset: true })).status).toBe(204);
    expect(await pair("kit")).toMatchObject({
      names: [
        { userId: tokenOf("kit"), displayName: "Kit" },
        { userId: tokenOf("lou"), displayName: "Lou" },
      ],
      togetherSince: "2025-02-14",
    });
    expect((await day("kit", { day: "2024-01-01" })).status).toBe(204);
    expect((await put("/v1/me", "lou", { displayName: null })).status).toBe(204);
    expect(await pair("lou")).toMatchObject({
      names: [{ userId: tokenOf("kit"), displayName: "Kit" }],
      togetherSince: "2024-01-01",
    });
  });

  it.each([
    ["an empty name", { displayName: "" }],
    ["untrimmed", { displayName: " Kit" }],
    ["too long", { displayName: "x".repeat(41) }],
    ["a control character", { displayName: "Ki\nt" }],
  ])("refuses %s with 400", async (_name, body) => {
    const response = await handler(
      request("/v1/me", "mo", { method: "PUT", body: JSON.stringify(body) }),
    );
    expect(response.status).toBe(400);
  });

  it("answers 404 InvalidInvite for a code nobody issued", async () => {
    const response = await claim("cal", "ABCD2345EF");
    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({ _tag: "InvalidInvite", reason: "unknown" });
  });

  it("tells the caller their own code apart from someone else's", async () => {
    const { code } = await invite("gus");
    const response = await claim("gus", code);
    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({ _tag: "InvalidInvite", reason: "own-code" });
  });

  it("answers 409 AlreadyPaired to a paired caller", async () => {
    const { code } = await invite("dee");
    await claim("eve", code);
    const other = await invite("fay");

    const claimed = await claim("eve", other.code);
    expect(claimed.status).toBe(409);
    expect(await claimed.json()).toEqual({ _tag: "AlreadyPaired" });

    const invited = await handler(request("/v1/invites", "eve"));
    expect(invited.status).toBe(409);
    expect(await invited.json()).toEqual({ _tag: "AlreadyPaired" });
  });

  it.each([
    ["a missing field", "{}"],
    ["broken JSON", "{"],
    ["a short code", JSON.stringify({ code: "ABC" })],
    ["a lowercase code", JSON.stringify({ code: "abcd2345ef" })],
    ["a symbol outside the alphabet", JSON.stringify({ code: "ABCD2345E0" })],
  ])("answers 400 for %s", async (_name, body) => {
    const response = await handler(request("/v1/invites/claim", "gia", { body }));
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({ _tag: "InvalidRequest" });
  });

  it.each([
    ["POST", "/v1/invites"],
    ["POST", "/v1/invites/claim"],
    ["DELETE", "/v1/pair"],
  ])("checks the session first on %s %s", async (method, path) => {
    const rejected = await handler(
      request(path, "rejected", { method, body: method === "POST" ? "{" : null }),
    );
    expect(rejected.status).toBe(401);
    const down = await handler(
      request(path, "down", { method, body: method === "POST" ? "{" : null }),
    );
    expect(down.status).toBe(503);
  });
});

describe("the pair snapshot with check-ins", () => {
  const checkedIn = (user: string): MoodCheckIn => ({
    user: Schema.decodeSync(UserId)(user),
    mood: "sleepy",
    note: "long night",
    at: 1_700_000_000_000,
  });
  const app = setup(
    makeInMemoryPairingRepository().repository,
    Layer.succeed(PairMoods, { latest: () => Effect.succeed([checkedIn(tokenOf("kim"))]) }),
  );
  afterAll(() => app.dispose());

  it("carries the members' latest check-ins", async () => {
    const { code } = Schema.decodeUnknownSync(CreateInviteResponse)(
      await (await app.handler(request("/v1/invites", "jo"))).json(),
    );
    await app.handler(request("/v1/invites/claim", "kim", { body: JSON.stringify({ code }) }));
    const seen = await app.handler(request("/v1/pair", "jo", { method: "GET" }));
    expect(seen.status).toBe(200);
    expect(await seen.json()).toMatchObject({ moods: [checkedIn(tokenOf("kim"))] });
  });
});

describe("pairing routes without storage", () => {
  const down = Effect.fail(new PairingUnavailable({ reason: "fake" }));
  const app = setup({
    saveInvite: () => down,
    claimInvite: () => down,
    findPair: () => down,
    pairedAt: () => down,
    findMembers: () => down,
    unpair: () => down,
    block: () => down,
    keep: () => down,
    kept: () => down,
    clearKept: () => down,
    noticePairEnded: () => down,
    pairedBefore: () => down,
    blocked: () => down,
    unblock: () => down,
    saveReport: () => down,
  });
  afterAll(() => app.dispose());

  it.each([
    ["POST", "/v1/invites", undefined],
    ["POST", "/v1/invites/claim", JSON.stringify({ code: "ABCD2345EF" })],
    ["DELETE", "/v1/pair", undefined],
    ["GET", "/v1/blocks", undefined],
    ["DELETE", `/v1/blocks/${"x".repeat(43)}`, undefined],
  ])("answers 503 on %s %s", async (method, path, body) => {
    const response = await app.handler(request(path, "ana", { method, body: body ?? null }));
    expect(response.status).toBe(503);
    expect(await response.json()).toEqual({ _tag: "Unavailable" });
  });
});
