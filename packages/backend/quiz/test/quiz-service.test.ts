import { Effect, Exit, Layer, Schema } from "effect";
import { describe, expect, it } from "vitest";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { Answers } from "@billet/contracts-flows/answers";
import type { QuizPlus } from "@billet/contracts-flows/quiz-api";
import { quizPacks } from "@billet/contracts-flows/quiz-catalog";
import { QuizAccess, type QuizPair } from "../src/quiz-access.ts";
import { QuizRepository } from "../src/quiz-repository.ts";
import { QuizService } from "../src/quiz-service.ts";
import { inMemoryQuizRepository } from "./in-memory-quiz-repository.ts";

const user = Schema.decodeSync(UserId);
const pair = Schema.decodeSync(PairId);
const answers = Schema.decodeUnknownSync(Answers);

const leo = user("leo");
const mia = user("mia");
const pairId = pair("pair-1");
const [couples] = quizPacks;
const slug = couples!.slug;
const version = couples!.version;

const leoAnswers = answers({
  evening: { _tag: "Single", option: "film" },
  dinner: { _tag: "Single", option: "take-turns" },
  tidy: { _tag: "Scale", value: 2 },
});
const miaAnswers = answers({
  evening: { _tag: "Single", option: "film" },
  dinner: { _tag: "Single", option: "together" },
  tidy: { _tag: "Scale", value: 5 },
});

const paired: ReadonlyMap<UserId, QuizPair> = new Map([
  [leo, { pairId, partnerId: mia }],
  [mia, { pairId, partnerId: leo }],
]);

const run = <A, E>(
  effect: Effect.Effect<A, E, QuizService>,
  options: {
    readonly pairs?: ReadonlyMap<UserId, QuizPair>;
    readonly open?: boolean;
    readonly plus?: QuizPlus;
    readonly repository?: Layer.Layer<QuizRepository>;
  } = {},
) =>
  Effect.runPromiseExit(
    effect.pipe(
      Effect.provide(
        QuizService.layer.pipe(
          Layer.provide(
            Layer.mergeAll(
              options.repository ?? inMemoryQuizRepository(),
              QuizAccess.fixed({
                pairs: options.pairs ?? paired,
                open: options.open ?? true,
                plus: options.plus ?? "offered",
              }),
            ),
          ),
        ),
      ),
    ),
  );

const valueOf = <A, E>(exit: Exit.Exit<A, E>): A => {
  if (Exit.isSuccess(exit)) return exit.value;
  throw new Error(`expected success, got ${String(exit.cause)}`);
};

const failureTag = <A, E>(exit: Exit.Exit<A, E>) =>
  Exit.isFailure(exit) ? JSON.stringify(exit.cause).match(/"_tag":"(Quiz[A-Za-z]+)"/)?.[1] : null;

const bothAnswer = Effect.gen(function* () {
  const quiz = yield* QuizService;
  const asLeo = yield* quiz.caller(leo, "1.1");
  const asMia = yield* quiz.caller(mia, "1.1");
  yield* quiz.answer(asLeo, { pack: slug, version, answers: leoAnswers });
  return yield* quiz.answer(asMia, { pack: slug, version, answers: miaAnswers });
});

describe("QuizService", () => {
  it("is a 404 while the quiz is closed to the caller", async () => {
    const exit = await run(
      Effect.gen(function* () {
        const quiz = yield* QuizService;
        return yield* quiz.caller(leo, "1.0");
      }),
      { open: false },
    );
    expect(failureTag(exit)).toBe("QuizNotFound");
  });

  it("keeps my answers and waits for the partner, with nothing to compare yet", async () => {
    const view = valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          const asLeo = yield* quiz.caller(leo, "1.1");
          return yield* quiz.answer(asLeo, { pack: slug, version, answers: leoAnswers });
        }),
      ),
    );
    expect(view).toMatchObject({ partner: "none", locked: false, sideBySide: null, reading: null });
    expect(view.mine).toEqual(leoAnswers);
    expect(JSON.stringify(view.quiz)).not.toMatch(/"talk"|"prompt"/);
  });

  it("shows side by side free once both answered, and the reading only with Plus", async () => {
    const free = valueOf(await run(bothAnswer));
    expect(free).toMatchObject({
      partner: "answered",
      locked: true,
      plus: "offered",
      reading: null,
    });
    expect([free.sideBySide?.matched, free.sideBySide?.total]).toEqual([1, 3]);
    const skipped = free.sideBySide?.questions.find((question) => question.step === "quiet-night");
    expect(skipped).toMatchObject({ mine: [], partner: [], matched: null });

    const withPlus = valueOf(await run(bothAnswer, { plus: "active" }));
    expect(withPlus.reading?.differences.map((difference) => difference.step)).toEqual([
      "dinner",
      "tidy",
    ]);
  });

  it("locks the answers once both answered, until the pair answers again", async () => {
    const repository = inMemoryQuizRepository();
    const exit = await run(
      Effect.gen(function* () {
        yield* bothAnswer;
        const quiz = yield* QuizService;
        const asLeo = yield* quiz.caller(leo, "1.1");
        return yield* quiz.answer(asLeo, { pack: slug, version, answers: miaAnswers });
      }),
      { repository },
    );
    expect(failureTag(exit)).toBe("QuizLocked");

    const again = valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          return yield* quiz.restart(yield* quiz.caller(mia, "1.1"), slug);
        }),
        { repository },
      ),
    );
    expect(again).toMatchObject({ mine: null, partner: "none", locked: false });
  });

  it("refuses an older version, answers that don't fit and an unknown pack", async () => {
    const answer = (request: Parameters<QuizService["Service"]["answer"]>[1]) =>
      run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          return yield* quiz.answer(yield* quiz.caller(leo, "1.1"), request);
        }),
      );
    expect(
      failureTag(await answer({ pack: slug, version: version + 1, answers: leoAnswers })),
    ).toBe("QuizLocked");
    const wrong = answers({ evening: { _tag: "Single", option: "nope" } });
    expect(failureTag(await answer({ pack: slug, version, answers: wrong }))).toBe(
      "QuizAnswersInvalid",
    );
    const unknown = Schema.decodeSync(Schema.String)("nope") as typeof slug;
    expect(failureTag(await answer({ pack: unknown, version, answers: leoAnswers }))).toBe(
      "QuizNotFound",
    );
  });

  it("counts answers given before pairing, never answers from another pair", async () => {
    const repository = inMemoryQuizRepository();
    const alone: ReadonlyMap<UserId, QuizPair> = new Map();
    valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          return yield* quiz.answer(yield* quiz.caller(leo, "1.1"), {
            pack: slug,
            version,
            answers: leoAnswers,
          });
        }),
        { repository, pairs: alone },
      ),
    );
    const view = valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          return yield* quiz.pack(yield* quiz.caller(mia, "1.1"), slug);
        }),
        { repository },
      ),
    );
    expect(view.partner).toBe("answered");

    const earlier = inMemoryQuizRepository();
    expect(valueOf(await run(bothAnswer, { repository: earlier })).locked).toBe(true);
    const otherPair: ReadonlyMap<UserId, QuizPair> = new Map([
      [mia, { pairId: pair("pair-2"), partnerId: leo }],
    ]);
    const later = valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          return yield* quiz.pack(yield* quiz.caller(mia, "1.1"), slug);
        }),
        { repository: earlier, pairs: otherPair },
      ),
    );
    expect(later).toMatchObject({ mine: null, partner: "none", locked: false });
  });

  it("lists every pack with both partners' progress, the first one free", async () => {
    const catalog = valueOf(
      await run(
        Effect.gen(function* () {
          const quiz = yield* QuizService;
          const asLeo = yield* quiz.caller(leo, "1.1");
          yield* quiz.answer(asLeo, { pack: slug, version, answers: leoAnswers });
          return yield* quiz.catalog(yield* quiz.caller(mia, "1.1"));
        }),
      ),
    );
    expect(catalog).toMatchObject({ paired: true, plus: "offered" });
    expect(catalog.packs[0]).toMatchObject({
      slug,
      access: "free",
      mine: "none",
      partner: "answered",
    });
  });
});
