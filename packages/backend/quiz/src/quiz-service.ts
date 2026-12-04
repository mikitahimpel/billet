import { Clock, Context, Effect, Layer } from "effect";
import type { Answer, Answers } from "@billet/contracts-flows/answers";
import type {
  QuizCatalogResponse,
  QuizPackResponse,
  QuizPlus,
  QuizProgress,
  SaveQuizAnswersRequest,
} from "@billet/contracts-flows/quiz-api";
import { quizPacks } from "@billet/contracts-flows/quiz-catalog";
import {
  packAccess,
  packSummaries,
  pairQuizOf,
  type QuizPack,
  reading,
  sideBySide,
} from "@billet/contracts-flows/quiz-pack";
import { answerFits } from "@billet/contracts-flows/scoring";
import type { UserId } from "@billet/contracts-domain/ids";
import { QuizAccess, type QuizPair } from "./quiz-access.ts";
import {
  QuizAnswersInvalid,
  QuizLocked,
  QuizNeedsPlus,
  QuizNotFound,
  type QuizUnavailable,
} from "./quiz-error.ts";
import { QuizRepository, type StoredQuizAnswers } from "./quiz-repository.ts";

/** Who is asking: their account, their pair if any, and the build that asks. */
export interface QuizCaller {
  readonly userId: UserId;
  readonly pair: QuizPair | undefined;
  readonly plus: QuizPlus;
}

export type QuizFailure = QuizNotFound | QuizUnavailable;

/** The quiz in the Us tab: packs, answers, side by side and the Plus reading. */
export class QuizService extends Context.Service<
  QuizService,
  {
    /** The caller, or `QuizNotFound` while the quiz is closed to them. */
    readonly caller: (userId: UserId, appVersion: string) => Effect.Effect<QuizCaller, QuizFailure>;
    readonly catalog: (caller: QuizCaller) => Effect.Effect<QuizCatalogResponse, QuizFailure>;
    readonly pack: (
      caller: QuizCaller,
      slug: string,
    ) => Effect.Effect<QuizPackResponse, QuizFailure>;
    readonly answer: (
      caller: QuizCaller,
      request: SaveQuizAnswersRequest,
    ) => Effect.Effect<
      QuizPackResponse,
      QuizFailure | QuizAnswersInvalid | QuizLocked | QuizNeedsPlus
    >;
    /** "Answer again": clears both partners' answers to the pack. */
    readonly restart: (
      caller: QuizCaller,
      slug: string,
    ) => Effect.Effect<QuizPackResponse, QuizFailure>;
    readonly deleteMine: (
      caller: QuizCaller,
      slug: string,
    ) => Effect.Effect<QuizPackResponse, QuizFailure>;
  }
>()("@billet/backend-quiz/QuizService") {
  static readonly layer: Layer.Layer<QuizService, never, QuizRepository | QuizAccess> =
    Layer.effect(
      QuizService,
      Effect.gen(function* () {
        const repository = yield* QuizRepository;
        const access = yield* QuizAccess;

        const caller = Effect.fn("QuizService.caller")(function* (
          userId: UserId,
          appVersion: string,
        ) {
          const pair = yield* access.pairOf(userId);
          const open = yield* access.open(pair?.pairId, appVersion);
          if (!open) return yield* new QuizNotFound();
          const plus = yield* access.plusFor(userId, pair, appVersion);
          return { userId, pair, plus };
        });

        const packOf = (slug: string) => {
          const position = quizPacks.findIndex((candidate) => candidate.slug === slug);
          const pack = quizPacks[position];
          return pack === undefined
            ? Effect.fail(new QuizNotFound())
            : Effect.succeed({ pack, access: packAccess(position) });
        };

        const membersOf = (caller: QuizCaller): ReadonlyArray<UserId> =>
          caller.pair === undefined ? [caller.userId] : [caller.userId, caller.pair.partnerId];

        /** Answers count only for the pack's current version and the pair they were given in. */
        const counts = (stored: StoredQuizAnswers, pack: QuizPack, caller: QuizCaller) =>
          stored.pack === pack.slug &&
          stored.version === pack.version &&
          (stored.pairId === null || stored.pairId === caller.pair?.pairId);

        const keptOf = (
          rows: ReadonlyArray<StoredQuizAnswers>,
          pack: QuizPack,
          caller: QuizCaller,
          userId: UserId | undefined,
        ) => rows.find((row) => row.userId === userId && counts(row, pack, caller));

        const progressOf = (row: StoredQuizAnswers | undefined): QuizProgress =>
          row === undefined ? "none" : "answered";

        const view = Effect.fn("QuizService.view")(function* (caller: QuizCaller, slug: string) {
          const { pack, access: packAccessLevel } = yield* packOf(slug);
          const rows = yield* repository.answersOf(membersOf(caller), pack.slug);
          const mine = keptOf(rows, pack, caller, caller.userId);
          const partner = keptOf(rows, pack, caller, caller.pair?.partnerId);
          const both = mine !== undefined && partner !== undefined;
          const response: QuizPackResponse = {
            quiz: pairQuizOf(pack),
            access: packAccessLevel,
            paired: caller.pair !== undefined,
            plus: caller.plus,
            mine: mine?.answers ?? null,
            partner: progressOf(partner),
            locked: both,
            sideBySide: both ? sideBySide(pack, mine.answers, partner.answers) : null,
            reading:
              both && caller.plus === "active"
                ? reading(pack, mine.answers, partner.answers)
                : null,
          };
          return { response, pack, access: packAccessLevel };
        });

        const catalog = Effect.fn("QuizService.catalog")(function* (caller: QuizCaller) {
          const rows = yield* repository.allAnswersOf(membersOf(caller));
          const summaries = packSummaries(quizPacks);
          const packs = summaries.map((summary, position) => {
            const pack = quizPacks[position];
            const mine = pack && keptOf(rows, pack, caller, caller.userId);
            const partner = pack && keptOf(rows, pack, caller, caller.pair?.partnerId);
            return { ...summary, mine: progressOf(mine), partner: progressOf(partner) };
          });
          return { packs, paired: caller.pair !== undefined, plus: caller.plus };
        });

        const fits = (pack: QuizPack, answers: Answers) =>
          Object.entries(answers).every(([step, answer]: [string, Answer]) => {
            const question = pack.questions.find((candidate) => candidate.id === step);
            return question !== undefined && answerFits(question, answer);
          });

        const answer = Effect.fn("QuizService.answer")(function* (
          caller: QuizCaller,
          request: SaveQuizAnswersRequest,
        ) {
          const current = yield* view(caller, request.pack);
          if (current.pack.version !== request.version) {
            return yield* new QuizLocked({ reason: "version" });
          }
          if (current.access === "plus" && caller.plus !== "active") {
            return yield* new QuizNeedsPlus();
          }
          if (current.response.locked) return yield* new QuizLocked({ reason: "locked" });
          if (!fits(current.pack, request.answers)) return yield* new QuizAnswersInvalid();
          const now = yield* Clock.currentTimeMillis;
          yield* repository.save({
            userId: caller.userId,
            pack: current.pack.slug,
            version: current.pack.version,
            pairId: caller.pair?.pairId ?? null,
            answers: request.answers,
            answeredAt: now,
          });
          return (yield* view(caller, request.pack)).response;
        });

        const restart = Effect.fn("QuizService.restart")(function* (
          caller: QuizCaller,
          slug: string,
        ) {
          const { pack } = yield* packOf(slug);
          yield* repository.remove(membersOf(caller), pack.slug);
          return (yield* view(caller, slug)).response;
        });

        const deleteMine = Effect.fn("QuizService.deleteMine")(function* (
          caller: QuizCaller,
          slug: string,
        ) {
          const { pack } = yield* packOf(slug);
          yield* repository.remove([caller.userId], pack.slug);
          return (yield* view(caller, slug)).response;
        });

        return QuizService.of({
          caller,
          catalog,
          pack: (caller, slug) => Effect.map(view(caller, slug), ({ response }) => response),
          answer,
          restart,
          deleteMine,
        });
      }),
    );
}
