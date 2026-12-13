// The Web flows answers of the stand-in API (scripts/stand-in.mjs): the Worker's own panel routes
// over in-memory stores, seeded with the couples quiz published once, a draft after it and a
// week of made-up counts, some under 5 so the page shows "too few".
import { AdminPanelRoutes, CurrentAdmin } from "@billet/backend-admin/admin-panel-api-live";
import { quietPanelServices } from "@billet/backend-admin/test/panel-stand-ins";
import { FlowEditor } from "@billet/backend-flows/flow-editor";
import { FlowRunStore } from "@billet/backend-flows/flow-run-store";
import { FlowStore } from "@billet/backend-flows/flow-store";
import { makeInMemoryFlowRunStore } from "@billet/backend-flows/test/in-memory-flow-run-store";
import { makeInMemoryFlowStore } from "@billet/backend-flows/test/in-memory-flow-store";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json" with { type: "json" };
import { Flow } from "@billet/contracts-flows/flow";
import { Effect, Layer, Schema } from "effect";
import { HttpRouter } from "effect/http";

const DAY = 86_400_000;
const SEED_DAYS = 7;
const by = "owner@example.com";

/** Visitors per day at the first step, and the share that reaches each later step. */
const START_PER_DAY = 40;
const KEPT_PER_STEP = 0.8;

const dayOf = (at: number) => new Date(at).toISOString().slice(0, 10);

export const makeFlows = async () => {
  const store = makeInMemoryFlowStore();
  const runs = makeInMemoryFlowRunStore();
  const quiz = Schema.decodeUnknownSync(Flow)(couplesQuiz);
  const now = Date.now();
  await Effect.runPromise(
    Effect.gen(function* () {
      yield* store.create({
        slug: quiz.slug,
        title: "Couples quiz",
        definition: quiz,
        by,
        at: now,
      });
      yield* store.publish({ slug: quiz.slug, expectedRevision: 1, by, at: now });
      yield* store.saveDraft({
        slug: quiz.slug,
        title: "Couples quiz",
        definition: { ...quiz, theme: "dusk" },
        expectedRevision: 2,
        by,
        at: now,
      });
      const increments = Array.from({ length: SEED_DAYS }, (_, back) => dayOf(now - back * DAY))
        .flatMap((day) =>
          quiz.steps.map((step, index) => ({
            flow: quiz.slug,
            version: 1,
            step: step.id,
            key: "viewed",
            day,
            count: Math.round(START_PER_DAY * KEPT_PER_STEP ** index),
          })),
        )
        .filter(({ count }) => count > 0);
      yield* runs.countSteps(increments);
    }),
  );
  const routes = AdminPanelRoutes.pipe(
    Layer.provide(
      Layer.mergeAll(
        FlowEditor.layer.pipe(
          Layer.provide(
            Layer.mergeAll(Layer.succeed(FlowStore, store), Layer.succeed(FlowRunStore, runs)),
          ),
        ),
        Layer.succeed(CurrentAdmin, { email: by }),
      ),
    ),
    Layer.provide(quietPanelServices(by)),
  );
  const { handler } = HttpRouter.toWebHandler(routes, { disableLogger: true });
  return handler;
};
