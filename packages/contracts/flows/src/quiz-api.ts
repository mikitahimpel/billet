import { Schema } from "effect";
import { Answers } from "./answers.ts";
import { FlowSlug } from "./flow.ts";
import {
  PackAccess,
  PackSummary,
  PackVersion,
  PairQuiz,
  Reading,
  SideBySide,
} from "./quiz-pack.ts";

/**
 * What the app reads and sends for the quiz in the Us tab (docs/plus-pair.md#data-and-routes).
 * Every route answers 404 while the `pair-report` flag is off for the caller; app 1.0 never calls
 * them.
 */

/** Whether someone's answers to a pack's current version are kept. */
export const QuizProgress = Schema.Literals(["none", "answered"]);
export type QuizProgress = typeof QuizProgress.Type;

/**
 * `active`: the pair has Plus, so the reading is there. `offered`: Plus is on sale to this caller
 * but the pair doesn't have it, so the app shows what the reading holds. `closed`: Plus is not
 * offered here (the flag, an age rule, no partner), so the app shows no Plus card at all.
 */
export const QuizPlus = Schema.Literals(["active", "offered", "closed"]);
export type QuizPlus = typeof QuizPlus.Type;

export const QuizPackEntry = Schema.Struct({
  ...PackSummary.fields,
  mine: QuizProgress,
  partner: QuizProgress,
});
export type QuizPackEntry = typeof QuizPackEntry.Type;

/** `GET /v1/quiz`: every pack in order, with both partners' progress. */
export const QuizCatalogResponse = Schema.Struct({
  packs: Schema.Array(QuizPackEntry),
  paired: Schema.Boolean,
  plus: QuizPlus,
});
export type QuizCatalogResponse = typeof QuizCatalogResponse.Type;

/**
 * `GET /v1/quiz/packs/<slug>`. `mine` is null until the caller answers. Once both answered the
 * answers are `locked` and `sideBySide` is there; `reading` only while `plus` is `active`.
 */
export const QuizPackResponse = Schema.Struct({
  quiz: PairQuiz,
  access: PackAccess,
  paired: Schema.Boolean,
  plus: QuizPlus,
  mine: Schema.NullOr(Answers),
  partner: QuizProgress,
  locked: Schema.Boolean,
  sideBySide: Schema.NullOr(SideBySide),
  reading: Schema.NullOr(Reading),
});
export type QuizPackResponse = typeof QuizPackResponse.Type;

/** `POST /v1/quiz/answers`: 409 once both answered or for an older version, 403 for a Plus pack
 * without Plus. Answers the pack as `QuizPackResponse`. */
export const SaveQuizAnswersRequest = Schema.Struct({
  pack: FlowSlug,
  version: PackVersion,
  answers: Answers,
});
export type SaveQuizAnswersRequest = typeof SaveQuizAnswersRequest.Type;

/** `POST /v1/quiz/restart` (both partners' answers) and `POST /v1/quiz/answers/delete` (mine). */
export const QuizPackRequest = Schema.Struct({ pack: FlowSlug });
export type QuizPackRequest = typeof QuizPackRequest.Type;
