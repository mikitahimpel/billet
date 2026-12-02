import { Clock, Effect, Exit, Layer } from "effect";
import { describe, expect, it } from "vitest";
import { FlowEditor } from "../src/flow-editor.ts";
import { FlowRunStore } from "../src/flow-run-store.ts";
import { FlowStore } from "../src/flow-store.ts";
import { makeInMemoryFlowRunStore } from "./in-memory-flow-run-store.ts";
import { makeInMemoryFlowStore } from "./in-memory-flow-store.ts";
import { freshSlug, quizAs } from "./quiz-fixture.ts";

const now = Date.UTC(2026, 11, 2, 12);
const by = "owner@example.com";
const fixedClock: Clock.Clock = {
  currentTimeMillis: Effect.succeed(now),
  currentTimeMillisUnsafe: () => now,
  currentTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  currentTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  monotonicTimeNanos: Effect.succeed(BigInt(now) * 1_000_000n),
  monotonicTimeNanosUnsafe: () => BigInt(now) * 1_000_000n,
  sleep: () => Effect.void,
};

const setup = () => {
  const runs = makeInMemoryFlowRunStore();
  const layer = FlowEditor.layer.pipe(
    Layer.provide(
      Layer.mergeAll(
        Layer.succeed(FlowStore, makeInMemoryFlowStore()),
        Layer.succeed(FlowRunStore, runs),
      ),
    ),
  );
  const run = <A, E>(effect: (editor: FlowEditor["Service"]) => Effect.Effect<A, E>) =>
    Effect.runPromiseExit(
      Effect.gen(function* () {
        return yield* effect(yield* FlowEditor);
      }).pipe(Effect.provide(layer), Effect.provideService(Clock.Clock, fixedClock)),
    );
  return { run, runs };
};

const tagOf = (exit: Exit.Exit<unknown, unknown>) =>
  Exit.isFailure(exit) ? JSON.stringify(exit.cause) : "success";

describe("the flow editor", () => {
  it("saves a draft with problems, lists them, and refuses to publish it", async () => {
    const { run } = setup();
    const definition = quizAs(freshSlug());
    const broken = { ...definition, disclaimer: "Just for fun." };
    const made = await run((editor) => editor.create({ title: "Couples", definition: broken, by }));
    expect(Exit.isSuccess(made) && made.value.problems.map(({ rule }) => rule)).toEqual([
      "disclaimer",
    ]);
    const publish = await run((editor) =>
      editor.publish({ slug: definition.slug, expectedRevision: 1, by }),
    );
    expect(tagOf(publish)).toContain("FlowHasProblems");
    const fixed = await run((editor) =>
      editor.saveDraft({
        slug: definition.slug,
        title: "Couples",
        definition,
        expectedRevision: 1,
        by,
      }),
    );
    expect(Exit.isSuccess(fixed) && fixed.value.problems).toEqual([]);
    const done = await run((editor) =>
      editor.publish({ slug: definition.slug, expectedRevision: 2, by }),
    );
    expect(Exit.isSuccess(done) && done.value.live).toEqual([{ version: 1, weight: 100 }]);
  });

  it("keeps a draft's slug and a title of 1 to 80 characters", async () => {
    const { run } = setup();
    const definition = quizAs(freshSlug());
    expect(tagOf(await run((editor) => editor.create({ title: " ", definition, by })))).toContain(
      "FlowInvalid",
    );
    await run((editor) => editor.create({ title: "Couples", definition, by }));
    const moved = await run((editor) =>
      editor.saveDraft({
        slug: definition.slug,
        title: "Couples",
        definition: quizAs(freshSlug()),
        expectedRevision: 1,
        by,
      }),
    );
    expect(tagOf(moved)).toContain("FlowInvalid");
  });

  it("opens the latest version when there is no draft, and says it is not a saved draft", async () => {
    const { run } = setup();
    const definition = quizAs(freshSlug());
    await run((editor) => editor.create({ title: "Couples", definition, by }));
    await run((editor) => editor.publish({ slug: definition.slug, expectedRevision: 1, by }));
    const detail = await run((editor) => editor.detail(definition.slug));
    expect(Exit.isSuccess(detail) && detail.value.draft.saved).toBe(false);
    expect(Exit.isSuccess(detail) && detail.value.versions.map(({ version }) => version)).toEqual([
      1,
    ]);
  });

  it("refuses variants and rollbacks to a version that is not published", async () => {
    const { run } = setup();
    const definition = quizAs(freshSlug());
    await run((editor) => editor.create({ title: "Couples", definition, by }));
    const draftLive = await run((editor) =>
      editor.rollback({ slug: definition.slug, version: 1, expectedRevision: 1, by }),
    );
    expect(tagOf(draftLive)).toContain("v1 is not a published version");
  });

  it("hides any count under 5 and sums the days of the range", async () => {
    const { run, runs } = setup();
    const definition = quizAs(freshSlug());
    await run((editor) => editor.create({ title: "Couples", definition, by }));
    await run((editor) => editor.publish({ slug: definition.slug, expectedRevision: 1, by }));
    const count = (step: string, key: string, day: string, value: number) => ({
      flow: definition.slug,
      version: 1,
      step,
      key,
      day,
      count: value,
    });
    await Effect.runPromise(
      runs.countSteps([
        count("intro", "viewed", "2026-12-01", 3),
        count("intro", "viewed", "2026-12-02", 3),
        count("paywall", "viewed", "2026-12-02", 4),
        count("intro", "viewed", "2026-10-01", 50),
      ]),
    );
    await Effect.runPromise(runs.countOptions([count("evening", "cook", "2026-12-02", 2)]));
    const counts = await run((editor) => editor.counts(definition.slug, 30));
    expect(Exit.isSuccess(counts) && counts.value.steps).toEqual([
      { version: 1, step: "intro", events: { viewed: 6 }, options: [] },
      { version: 1, step: "paywall", events: { viewed: null }, options: [] },
    ]);
  });
});
