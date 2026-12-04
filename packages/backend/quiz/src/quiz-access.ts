import { Context, Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { QuizPlus } from "@billet/contracts-flows/quiz-api";
import type { QuizUnavailable } from "./quiz-error.ts";

/** The caller's pair and partner, or none while they are not paired. */
export interface QuizPair {
  readonly pairId: PairId;
  readonly partnerId: UserId;
}

/**
 * What the quiz needs from outside its context. `platform` answers it: `open` from the
 * `pair-report` flag (always on the dev stage), `plusFor` from the Plus gate and the pair's
 * subscription, `pairOf` from pairing. Tests use `QuizAccess.fixed`.
 */
export class QuizAccess extends Context.Service<
  QuizAccess,
  {
    readonly pairOf: (userId: UserId) => Effect.Effect<QuizPair | undefined, QuizUnavailable>;
    readonly open: (
      pairId: PairId | undefined,
      appVersion: string,
    ) => Effect.Effect<boolean, QuizUnavailable>;
    readonly plusFor: (
      userId: UserId,
      pair: QuizPair | undefined,
      appVersion: string,
    ) => Effect.Effect<QuizPlus, QuizUnavailable>;
  }
>()("@billet/backend-quiz/QuizAccess") {
  static readonly fixed = (options: {
    readonly pairs: ReadonlyMap<UserId, QuizPair>;
    readonly open: boolean;
    readonly plus: QuizPlus;
  }) =>
    Layer.succeed(QuizAccess, {
      pairOf: (userId) => Effect.succeed(options.pairs.get(userId)),
      open: () => Effect.succeed(options.open),
      plusFor: (_userId, pair) => Effect.succeed(pair === undefined ? "closed" : options.plus),
    });
}
