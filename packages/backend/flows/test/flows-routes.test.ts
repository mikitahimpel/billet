import { Clock, Effect, Layer, Redacted, Schema } from "effect";
import { Digest, Mac, SecureRandom } from "effect/crypto";
import { HttpRouter } from "effect/http";
import { describe, expect, it } from "vitest";
import { AuthService } from "@billet/backend-auth/auth-service";
import { DeviceId, UserId } from "@billet/contracts-domain/ids";
import type { Flow } from "@billet/contracts-flows/flow";
import {
  ClaimCodeResponse,
  ClaimResponse,
  flowRoutes,
  OpenPartnerLinkResponse,
  PartnerLinkResponse,
  ResultResponse,
  StartCheckoutResponse,
  StartRunResponse,
} from "@billet/contracts-flows/web-api";
import { NoCheckout } from "../src/checkout-provider.ts";
import { FlowRunStore } from "../src/flow-run-store.ts";
import { FlowStore } from "../src/flow-store.ts";
import { ClaimSwitch, FlowsConfig, FlowsSwitch } from "../src/flows-config.ts";
import { flowPreflight, FlowsRoutes } from "../src/flows-routes.ts";
import { FlowsService } from "../src/flows-service.ts";
import { MockCheckout, mockSignatureHeader } from "../src/mock-checkout.ts";
import { RunEventGate } from "../src/run-event-gate.ts";
import { makeInMemoryFlowRunStore } from "./in-memory-flow-run-store.ts";
import { makeInMemoryFlowStore } from "./in-memory-flow-store.ts";
import { makeInMemoryWebPlus } from "./in-memory-web-plus.ts";
import { answersFor, freshSlug, quizAs } from "./quiz-fixture.ts";

const now = Date.UTC(2026, 11, 2, 12);
const day = 86_400_000;
const fixedClock: Clock.Clock = {
  currentTimeMillis: Effect.succeed(now),
  currentTimeMillisUnsafe: () => now,
  currentTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  currentTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  monotonicTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  monotonicTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  sleep: () => Effect.void,
};
const api = "https://api.test";
const site = "https://site.test";
const decodeUser = Schema.decodeSync(UserId);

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
      return Effect.succeed({
        userId: decodeUser(raw),
        deviceId: Schema.decodeSync(DeviceId)(`device-${raw}`),
        sessionHash: `hash-${raw}`,
      });
    },
  }),
);

const cryptoLayer = Layer.mergeAll(
  Digest.layerWebCrypto,
  SecureRandom.layerWebCrypto,
  Mac.layerWebCrypto.pipe(Layer.provide(SecureRandom.layerWebCrypto)),
);

const setup = (
  options: { readonly open?: boolean; readonly claimOpen?: boolean; readonly sells?: boolean } = {},
) => {
  const flows = makeInMemoryFlowStore();
  const runs = makeInMemoryFlowRunStore();
  const plus = makeInMemoryWebPlus();
  const seen = new Set<string>();
  const gate = Layer.succeed(
    RunEventGate,
    RunEventGate.of({
      first: (key) =>
        Effect.sync(() => {
          const first = !seen.has(key);
          seen.add(key);
          return first;
        }),
    }),
  );
  const provider =
    options.sells === false ? NoCheckout : MockCheckout(api).pipe(Layer.provide(cryptoLayer));
  const app = HttpRouter.toWebHandler(
    FlowsRoutes.pipe(
      Layer.provide(FlowsService.layer),
      Layer.provideMerge(
        Layer.mergeAll(
          provider,
          FakeAuth,
          gate,
          plus.layer,
          FlowsSwitch.fixed(options.open ?? true),
          ClaimSwitch.fixed(options.claimOpen ?? true),
          Layer.succeed(FlowsConfig, { siteOrigin: site }),
          Layer.succeed(FlowStore, flows),
          Layer.succeed(FlowRunStore, runs),
          cryptoLayer,
        ),
      ),
    ),
    {
      disableLogger: true,
      middleware: (effect) => Effect.provideService(effect, Clock.Clock, fixedClock),
    },
  );
  return { flows, runs, plus, handler: app.handler };
};

type App = ReturnType<typeof setup>;

const post = (app: App, path: string, body: unknown, headers: Record<string, string> = {}) =>
  app.handler(
    new Request(`${api}${path}`, {
      method: "POST",
      headers: { "content-type": "application/json", ...headers },
      body: JSON.stringify(body),
    }),
  );

const get = (app: App, path: string) => app.handler(new Request(`${api}${path}`));

const json = async <A, I>(schema: Schema.Codec<A, I>, response: Response) => {
  expect(response.status).toBe(200);
  return Schema.decodeUnknownSync(schema)(await response.json());
};

const tagOf = async (response: Response) => ((await response.json()) as { _tag: string })._tag;

/** A flow published as version 1 under a fresh slug. */
const published = async (app: App): Promise<Flow> => {
  const slug = freshSlug();
  const definition = quizAs(slug);
  const by = "owner@example.com";
  await Effect.runPromise(app.flows.create({ slug, title: "Couples", definition, by, at: now }));
  await Effect.runPromise(app.flows.publish({ slug, expectedRevision: 1, by, at: now }));
  return definition;
};

const started = async (app: App, flow: Flow) =>
  json(StartRunResponse, await post(app, flowRoutes.startRun.path, { slug: flow.slug }));

const keep = (
  app: App,
  flow: Flow,
  run: string,
  age: string,
  answers = answersFor(flow),
  partner?: string,
) =>
  post(app, flowRoutes.keepAnswers.path, {
    run,
    slug: flow.slug,
    version: 1,
    age,
    answers,
    ...(partner === undefined ? {} : { partner }),
  });

const checkout = (app: App, flow: Flow, run: string, age = "18+") =>
  post(app, flowRoutes.startCheckout.path, {
    run,
    slug: flow.slug,
    version: 1,
    age,
    step: "paywall",
    plan: "yearly",
    adult: true,
  });

/** The mock page's Pay button for a started checkout; answers where it redirects. */
const pay = async (app: App, url: string) => {
  const response = await app.handler(
    new Request(url, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: "outcome=pay",
    }),
  );
  expect(response.status).toBe(303);
  return response.headers.get("location") ?? "";
};

describe("flow routes while the switch is off", () => {
  it.each(Object.entries(flowRoutes))("%s answers 404", async (_, route) => {
    const app = setup({ open: false });
    const path = route.path.replace("*", "x");
    const response = await app.handler(
      new Request(`${api}${path}`, {
        method: route.method,
        ...(route.method === "POST" ? { body: "{}" } : {}),
      }),
    );
    expect(response.status).toBe(404);
  });
});

describe("a run", () => {
  it("starts only on a published flow and is told its version", async () => {
    const app = setup();
    const unknown = await post(app, flowRoutes.startRun.path, { slug: freshSlug() });
    expect(unknown.status).toBe(404);
    const flow = await published(app);
    const run = await started(app, flow);
    expect(run.version).toBe(1);
    expect(run.run).toMatch(/^[0-9a-f]{32}$/);
  });

  it("serves a published version for a minute of caching and never a draft", async () => {
    const app = setup();
    const flow = await published(app);
    const served = await get(app, `/v1/flows/versions/${flow.slug}/1`);
    expect(served.status).toBe(200);
    expect(served.headers.get("cache-control")).toContain("public");
    expect(served.headers.get("access-control-allow-origin")).toBe("*");
    expect(((await served.json()) as Flow).slug).toBe(flow.slug);
    await Effect.runPromise(
      app.flows.saveDraft({
        slug: flow.slug,
        title: "Couples",
        definition: flow,
        expectedRevision: 2,
        by: "owner@example.com",
        at: now,
      }),
    );
    expect((await get(app, `/v1/flows/versions/${flow.slug}/2`)).status).toBe(404);
    expect((await get(app, `/v1/flows/versions/${flow.slug}/1/x`)).status).toBe(404);
  });

  it("answers a browser's preflight for flow routes only", () => {
    const preflight = flowPreflight(new Request(`${api}/v1/flows/runs`, { method: "OPTIONS" }));
    expect(preflight?.status).toBe(204);
    expect(preflight?.headers.get("access-control-allow-origin")).toBe("*");
    expect(flowPreflight(new Request(`${api}/v1/notes`, { method: "OPTIONS" }))).toBeUndefined();
  });
});

describe("step counts", () => {
  const events = (flow: Flow, run: string, age: string, list: ReadonlyArray<unknown>) => ({
    run,
    slug: flow.slug,
    version: 1,
    age,
    events: list,
  });

  it("refuses every event of a run under 16, so nothing is counted", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    for (const age of ["under-13", "13-15"]) {
      const response = await post(
        app,
        flowRoutes.sendEvents.path,
        events(flow, run, age, [{ step: "intro", event: "viewed" }]),
      );
      expect(response.status).toBe(403);
    }
    expect(await Effect.runPromise(app.runs.stepCounts(flow.slug, "2000-01-01"))).toEqual([]);
  });

  it("counts each step's event once per run, and the options chosen", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    const batch = events(flow, run, "18+", [
      { step: "intro", event: "viewed" },
      { step: "evening", event: "answered", options: ["cook"] },
      { step: "quiet-night", event: "answered", options: ["4"] },
      { step: "age", event: "answered" },
    ]);
    expect((await post(app, flowRoutes.sendEvents.path, batch)).status).toBe(204);
    expect((await post(app, flowRoutes.sendEvents.path, batch)).status).toBe(204);
    const steps = await Effect.runPromise(app.runs.stepCounts(flow.slug, "2000-01-01"));
    expect(steps.map(({ step, event, count }) => [step, event, count]).toSorted()).toEqual(
      [
        ["age", "answered", 1],
        ["evening", "answered", 1],
        ["intro", "viewed", 1],
        ["quiet-night", "answered", 1],
      ].toSorted(),
    );
    const options = await Effect.runPromise(app.runs.optionCounts(flow.slug, "2000-01-01"));
    expect(options.map(({ step, option }) => `${step}=${option}`).toSorted()).toEqual([
      "evening=cook",
      "quiet-night=4",
    ]);
  });

  it("refuses an event that cannot happen on its step, and the server's own events", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    const refused = [
      { step: "nope", event: "viewed" },
      { step: "intro", event: "continued" },
      { step: "evening", event: "answered", options: ["swim"] },
      { step: "age", event: "answered", options: ["18"] },
      { step: "paywall", event: "paid" },
    ];
    for (const event of refused) {
      const response = await post(
        app,
        flowRoutes.sendEvents.path,
        events(flow, run, "18+", [event]),
      );
      expect(response.status, JSON.stringify(event)).toBe(400);
    }
  });
});

describe("answers, the partner and the result", () => {
  it("keeps answers only from 16, and only answers that fit the questions", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    expect((await keep(app, flow, run, "13-15")).status).toBe(403);
    const wrong = { ...answersFor(flow), evening: { _tag: "Single", option: "swim" } };
    expect((await keep(app, flow, run, "18+", wrong as never)).status).toBe(400);
    expect((await keep(app, flow, run, "16-17")).status).toBe(204);
    const result = await json(ResultResponse, await post(app, flowRoutes.getResult.path, { run }));
    expect(result.readBack.length).toBe(10);
    expect(result.comparison).toBeNull();
    expect(result.report).toBeNull();
  });

  it("gives the partner the same version, a free count, and the first person the comparison", async () => {
    const app = setup();
    const flow = await published(app);
    const first = await started(app, flow);
    await keep(app, flow, first.run, "18+");
    const link = await json(
      PartnerLinkResponse,
      await post(app, flowRoutes.makePartnerLink.path, { run: first.run }),
    );
    expect(link.expiresAt).toBe(now + 30 * day);
    const opened = await json(
      OpenPartnerLinkResponse,
      await post(app, flowRoutes.openPartnerLink.path, { token: link.token }),
    );
    expect(opened).toEqual({ slug: flow.slug, version: 1 });
    const partnerAnswers = answersFor(flow, 1);
    const young = await post(app, flowRoutes.compare.path, {
      partner: link.token,
      age: "13-15",
      answers: partnerAnswers,
    });
    expect(young.status).toBe(403);
    const free = await post(app, flowRoutes.compare.path, {
      partner: link.token,
      age: "16-17",
      answers: partnerAnswers,
    });
    expect(free.status).toBe(200);
    expect(await free.json()).toMatchObject({ total: 10 });
    const partner = await started(app, flow);
    const kept = await keep(app, flow, partner.run, "16-17", partnerAnswers, link.token);
    expect(kept.status).toBe(204);
    const result = await json(
      ResultResponse,
      await post(app, flowRoutes.getResult.path, { run: first.run }),
    );
    expect(result.comparison?.total).toBe(10);
    expect(result.report).toBeNull();
    const theirs = await json(
      ResultResponse,
      await post(app, flowRoutes.getResult.path, { run: partner.run }),
    );
    expect(theirs.comparison).toEqual(result.comparison);
  });

  it("deletes the answers on request", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    await keep(app, flow, run, "18+");
    expect((await post(app, flowRoutes.deleteAnswers.path, { run })).status).toBe(204);
    expect((await post(app, flowRoutes.getResult.path, { run })).status).toBe(404);
  });
});

describe("checkout and claim", () => {
  it("sells only to 18 and over, and not where there is no provider", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    expect((await checkout(app, flow, run, "16-17")).status).toBe(403);
    const closed = setup({ sells: false });
    const other = await published(closed);
    const response = await checkout(closed, other, (await started(closed, other)).run);
    expect(response.status).toBe(503);
    expect(await tagOf(response)).toBe("NotOnSale");
  });

  it("refuses a checkout from a step that is not a paywall", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    const response = await post(app, flowRoutes.startCheckout.path, {
      run,
      slug: flow.slug,
      version: 1,
      age: "18+",
      step: "intro",
      plan: "yearly",
      adult: true,
    });
    expect(response.status).toBe(400);
  });

  it("pays on the mock page, gives a claim code, and lands Plus on the first account", async () => {
    const app = setup();
    const flow = await published(app);
    const first = await started(app, flow);
    await keep(app, flow, first.run, "18+");
    const sale = await json(StartCheckoutResponse, await checkout(app, flow, first.run));
    expect(sale.url).toBe(`${api}/v1/flows/mock-checkout/${sale.reference}`);

    const page = await get(app, `/v1/flows/mock-checkout/${sale.reference}`);
    expect(page.status).toBe(200);
    expect(await page.text()).toContain("Test checkout. No money moves.");

    const early = await post(app, flowRoutes.claimCode.path, { reference: sale.reference });
    expect(early.status).toBe(409);

    const landing = await pay(app, sale.url);
    expect(landing).toBe(`${site}/quiz/${flow.slug}/done/?ref=${sale.reference}`);

    const { code } = await json(
      ClaimCodeResponse,
      await post(app, flowRoutes.claimCode.path, { reference: sale.reference }),
    );
    const claimed = await json(
      ClaimResponse,
      await post(app, flowRoutes.claim.path, { code }, { authorization: "Bearer buyer" }),
    );
    expect(claimed).toEqual({ productId: "com.ourio.app.plus.yearly", expiresAt: now + 7 * day });
    const bound = app.plus.bound.get(`mock-${sale.reference}`);
    expect(bound?.userId).toBe("buyer");
    expect(bound?.subscription.periods).toMatchObject([{ trial: true }]);

    const spent = await post(
      app,
      flowRoutes.claim.path,
      { code },
      { authorization: "Bearer other" },
    );
    expect(spent.status).toBe(404);
    const after = await post(app, flowRoutes.claimCode.path, { reference: sale.reference });
    expect(after.status).toBe(409);

    const counts = await Effect.runPromise(app.runs.stepCounts(flow.slug, "2000-01-01"));
    expect(counts.map(({ event }) => event).toSorted()).toEqual([
      "app-claimed",
      "checkout-started",
      "paid",
    ]);
  });

  it("tells the signed-in app whether it may take a claim code, under both switches", async () => {
    const probe = (app: App, headers: Record<string, string>) =>
      app.handler(new Request(`${api}${flowRoutes.claimOpen.path}`, { headers }));
    const signedIn = { authorization: "Bearer buyer" };
    expect((await probe(setup(), signedIn)).status).toBe(204);
    expect((await probe(setup(), {})).status).toBe(401);
    expect((await probe(setup({ claimOpen: false }), signedIn)).status).toBe(404);
    expect((await probe(setup({ open: false }), signedIn)).status).toBe(404);
    const closed = await post(
      setup({ claimOpen: false }),
      flowRoutes.claim.path,
      { code: "ABCDE23456" },
      signedIn,
    );
    expect(closed.status).toBe(404);
  });

  it("shows the full report on the success page once the partner has answered", async () => {
    const app = setup();
    const flow = await published(app);
    const first = await started(app, flow);
    await keep(app, flow, first.run, "18+");
    const link = await json(
      PartnerLinkResponse,
      await post(app, flowRoutes.makePartnerLink.path, { run: first.run }),
    );
    const partner = await started(app, flow);
    await keep(app, flow, partner.run, "18+", answersFor(flow, 1), link.token);
    const { reference, url } = await json(
      StartCheckoutResponse,
      await checkout(app, flow, first.run),
    );
    const before = await json(
      ResultResponse,
      await post(app, flowRoutes.getResult.path, { reference }),
    );
    expect(before.report).toBeNull();
    await pay(app, url);
    const after = await json(
      ResultResponse,
      await post(app, flowRoutes.getResult.path, { reference }),
    );
    expect(after.report?.questions.length).toBe(10);
  });

  it("never gives Plus to an account that said it is 13 to 17", async () => {
    const app = setup();
    app.plus.minors.add(decodeUser("teen"));
    const response = await post(
      app,
      flowRoutes.claim.path,
      { code: "ABCDEFGHJK" },
      { authorization: "Bearer teen" },
    );
    expect(response.status).toBe(403);
  });

  it("keeps a subscription on the account that claimed it first", async () => {
    const app = setup();
    const flow = await published(app);
    const { run } = await started(app, flow);
    const { reference, url } = await json(StartCheckoutResponse, await checkout(app, flow, run));
    await pay(app, url);
    const codeFor = async () =>
      (await json(ClaimCodeResponse, await post(app, flowRoutes.claimCode.path, { reference })))
        .code;
    const code = await codeFor();
    app.plus.bound.set(`mock-${reference}`, {
      userId: decodeUser("someone-else"),
      subscription: {
        subscriptionId: `mock-${reference}`,
        productId: "com.ourio.app.plus.yearly",
        environment: "Mock",
        expiresAt: now,
        autoRenew: true,
        periods: [],
      },
    });
    const taken = await post(
      app,
      flowRoutes.claim.path,
      { code },
      { authorization: "Bearer buyer" },
    );
    expect(taken.status).toBe(409);
    expect(await tagOf(taken)).toBe("Taken");
  });

  it("refuses a webhook whose signature does not check out", async () => {
    const app = setup();
    const response = await post(
      app,
      flowRoutes.webhook.path,
      { events: [] },
      { [mockSignatureHeader]: "00" },
    );
    expect(response.status).toBe(401);
  });
});
