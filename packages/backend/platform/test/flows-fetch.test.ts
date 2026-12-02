import { createExecutionContext, waitOnExecutionContext } from "cloudflare:test";
import { env } from "cloudflare:workers";
import { Effect, Layer, Schema, Scope } from "effect";
import { beforeAll, describe, expect, it } from "vitest";
import { defineExperiments, registry } from "@billet/backend-flags/experiments";
import { FlowStore } from "@billet/backend-flows/flow-store";
import { answersFor, freshSlug, quizAs } from "@billet/backend-flows/test/quiz-fixture";
import type { Flow } from "@billet/contracts-flows/flow";
import {
  ClaimCodeResponse,
  ClaimResponse,
  flowRoutes,
  StartCheckoutResponse,
  StartRunResponse,
} from "@billet/contracts-flows/web-api";
import { SessionResponse } from "@billet/contracts-http-api/auth";
import { respondApi } from "../src/api-fetch.ts";
import { routeLabel } from "../src/observability.ts";
import { FlowStoreLive } from "../src/flow-store-live.ts";
import { resetDirectory } from "./directory-migrations.ts";
import { testNowOf } from "./test-now.ts";

const onForEveryone = (key: string) => ({
  key,
  kind: "flag" as const,
  variants: { off: 0, on: 1 },
  default: "on",
  exposure: 100,
  killed: false,
});

/** `web-flows` and `web-claim` on for everyone, as the owner would switch them on. */
const flowsOn = defineExperiments([onForEveryone("web-flows"), onForEveryone("web-claim")]);

/** The quiz served, but the app not yet offered the claim. */
const claimOff = defineExperiments([onForEveryone("web-flows")]);

const origin = "https://api.test";

const send = async (
  request: Request,
  options: { readonly stage?: string; readonly experiments?: typeof flowsOn } = {},
) => {
  const ctx = createExecutionContext();
  const stageEnv = { ...env, ...(options.stage === undefined ? {} : { STAGE: options.stage }) };
  const response = await respondApi(request, stageEnv, ctx, options.experiments ?? flowsOn);
  await waitOnExecutionContext(ctx);
  return response;
};

const post = (path: string, body: unknown, headers: Record<string, string> = {}) =>
  new Request(`${origin}${path}`, {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: JSON.stringify(body),
  });

const decode = async <A, I>(schema: Schema.Codec<A, I>, response: Response) => {
  expect(response.status, await response.clone().text()).toBe(200);
  return Schema.decodeUnknownSync(schema)(await response.json());
};

const publishedFlow = async (): Promise<Flow> => {
  const store = await Effect.runPromise(
    Effect.gen(function* () {
      const context = yield* Layer.buildWithScope(FlowStoreLive(env.DB), yield* Scope.make());
      return context.mapUnsafe.get(FlowStore.key) as FlowStore["Service"];
    }),
  );
  const slug = freshSlug();
  const definition = quizAs(slug);
  const by = "owner@example.com";
  const at = testNowOf(env);
  await Effect.runPromise(store.create({ slug, title: "Couples", definition, by, at }));
  await Effect.runPromise(store.publish({ slug, expectedRevision: 1, by, at }));
  return definition;
};

beforeAll(async () => {
  await resetDirectory();
});

describe("web flows in the Worker", () => {
  it("answers 404 on every flow route while the real registry keeps the flag off", async () => {
    const flow = await publishedFlow();
    const response = await send(post(flowRoutes.startRun.path, { slug: flow.slug }), {
      experiments: registry,
    });
    expect(response.status).toBe(404);
  });

  it("answers a browser's preflight before anything else", async () => {
    const response = await send(
      new Request(`${origin}${flowRoutes.keepAnswers.path}`, { method: "OPTIONS" }),
    );
    expect(response.status).toBe(204);
    expect(response.headers.get("access-control-allow-origin")).toBe("*");
  });

  it("labels flow routes by their template, never by a token in the path", () => {
    expect(routeLabel("GET", "/v1/flows/mock-checkout/0123456789abcdef0123456789abcdef")).toBe(
      "GET /v1/flows/mock-checkout/*",
    );
    expect(routeLabel("POST", "/v1/flows/claim")).toBe("POST /v1/flows/claim");
    expect(routeLabel("GET", "/v1/flows/claim")).toBe("GET /v1/flows/claim");
  });

  it("says Not on sale where the stage has no provider", async () => {
    const flow = await publishedFlow();
    const { run } = await decode(
      StartRunResponse,
      await send(post(flowRoutes.startRun.path, { slug: flow.slug })),
    );
    const response = await send(
      post(flowRoutes.startCheckout.path, {
        run,
        slug: flow.slug,
        version: 1,
        age: "18+",
        step: "paywall",
        plan: "monthly",
        adult: true,
      }),
      { stage: "prod" },
    );
    expect(response.status).toBe(503);
    expect(await response.json()).toEqual({ _tag: "NotOnSale" });
  });

  it("runs a quiz to a mock payment on dev, and the app's claim lands Plus on the account", async () => {
    const flow = await publishedFlow();
    const dev = { stage: "dev" };
    const { run, version } = await decode(
      StartRunResponse,
      await send(post(flowRoutes.startRun.path, { slug: flow.slug }), dev),
    );
    const kept = await send(
      post(flowRoutes.keepAnswers.path, {
        run,
        slug: flow.slug,
        version,
        age: "18+",
        answers: answersFor(flow),
      }),
      dev,
    );
    expect(kept.status).toBe(204);
    const counted = await send(
      post(flowRoutes.sendEvents.path, {
        run,
        slug: flow.slug,
        version,
        age: "18+",
        events: [
          { step: "intro", event: "viewed" },
          { step: "paywall", event: "continued" },
        ],
      }),
      dev,
    );
    expect(counted.status).toBe(204);

    const sale = await decode(
      StartCheckoutResponse,
      await send(
        post(flowRoutes.startCheckout.path, {
          run,
          slug: flow.slug,
          version,
          age: "18+",
          step: "paywall",
          plan: "monthly",
          adult: true,
        }),
        dev,
      ),
    );
    const page = await send(new Request(sale.url), dev);
    expect(page.status).toBe(200);
    expect(await page.text()).toContain("No money moves.");
    const paid = await send(
      new Request(sale.url, {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded" },
        body: "outcome=pay",
      }),
      dev,
    );
    expect(paid.status).toBe(303);
    expect(paid.headers.get("location")).toBe(
      `https://ourio.app/quiz/${flow.slug}/done/?ref=${sale.reference}`,
    );

    const { code } = await decode(
      ClaimCodeResponse,
      await send(post(flowRoutes.claimCode.path, { reference: sale.reference }), dev),
    );
    const session = await decode(
      SessionResponse,
      await send(post("/v1/auth/anonymous", { accountKey: "w".repeat(43) }), dev),
    );
    const bearer = { authorization: `Bearer ${session.sessionToken}` };
    const probe = (experiments: typeof flowsOn) =>
      send(new Request(`${origin}${flowRoutes.claimOpen.path}`, { headers: bearer }), {
        ...dev,
        experiments,
      });
    expect((await probe(claimOff)).status).toBe(404);
    const refused = await send(post(flowRoutes.claim.path, { code }, bearer), {
      ...dev,
      experiments: claimOff,
    });
    expect(refused.status).toBe(404);
    expect((await probe(flowsOn)).status).toBe(204);
    const claimed = await decode(
      ClaimResponse,
      await send(post(flowRoutes.claim.path, { code }, bearer), dev),
    );
    expect(claimed.productId).toBe("com.ourio.app.plus.monthly");

    const rows = await env.DB.prepare(
      "SELECT source, environment, user_id FROM plus_subscriptions WHERE original_transaction_id = ?",
    )
      .bind(`mock-${sale.reference}`)
      .all();
    expect(rows.results).toEqual([{ source: "web", environment: "Mock", user_id: session.userId }]);

    const counts = await env.DB.prepare(
      "SELECT step, event, count FROM flow_step_days WHERE flow = ? ORDER BY step, event",
    )
      .bind(flow.slug)
      .all();
    expect(counts.results).toEqual([
      { step: "intro", event: "viewed", count: 1 },
      { step: "paywall", event: "app-claimed", count: 1 },
      { step: "paywall", event: "checkout-started", count: 1 },
      { step: "paywall", event: "continued", count: 1 },
      { step: "paywall", event: "paid", count: 1 },
    ]);
    const stored = await env.DB.prepare("SELECT run_hash, answers FROM flow_runs").all<{
      run_hash: string;
    }>();
    expect(JSON.stringify(stored.results)).not.toContain(run);
  });
});
