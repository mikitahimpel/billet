import { Context, type Effect } from "effect";
import type { Answers } from "@billet/contracts-flows/answers";
import type { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { QuizUnavailable } from "./quiz-error.ts";

/**
 * One person's answers to one pack. `pairId` is the pair they were in when they answered, null
 * before they had one: an inviter answers before the partner joins, and those answers count in
 * the pair they then form. Answers kept under another pair never count.
 */
export interface StoredQuizAnswers {
  readonly userId: UserId;
  readonly pack: string;
  readonly version: number;
  readonly pairId: PairId | null;
  readonly answers: Answers;
  readonly answeredAt: EpochMillis;
}

/** Answers per account, not in the pair room (docs/plus-pair.md#data-and-routes). */
export class QuizRepository extends Context.Service<
  QuizRepository,
  {
    /** The kept answers of these users to `pack`, at most one each. */
    readonly answersOf: (
      users: ReadonlyArray<UserId>,
      pack: string,
    ) => Effect.Effect<ReadonlyArray<StoredQuizAnswers>, QuizUnavailable>;
    /** Every pack's answers of these users. */
    readonly allAnswersOf: (
      users: ReadonlyArray<UserId>,
    ) => Effect.Effect<ReadonlyArray<StoredQuizAnswers>, QuizUnavailable>;
    /** Replaces the user's answers to the pack. */
    readonly save: (answers: StoredQuizAnswers) => Effect.Effect<void, QuizUnavailable>;
    readonly remove: (
      users: ReadonlyArray<UserId>,
      pack: string,
    ) => Effect.Effect<void, QuizUnavailable>;
  }
>()("@billet/backend-quiz/QuizRepository") {}
