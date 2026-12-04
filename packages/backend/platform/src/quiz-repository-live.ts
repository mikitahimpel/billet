import { and, eq, inArray } from "drizzle-orm";
import { Effect, Layer, Schema } from "effect";
import { Answers } from "@billet/contracts-flows/answers";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { QuizUnavailable } from "@billet/backend-quiz/quiz-error";
import { QuizRepository, type StoredQuizAnswers } from "@billet/backend-quiz/quiz-repository";
import { spanMethods } from "@billet/backend-observability/span-methods";
import { type DirectoryDatabase, openDirectoryDatabase } from "./directory-database.ts";
import { quizAnswers } from "./directory-schema.ts";

/** A test fails if the table's columns differ. */
export const QuizAnswerRow = Schema.Struct({
  userId: Schema.String,
  pack: Schema.String,
  version: Schema.Int,
  pairId: Schema.NullOr(Schema.String),
  answers: Schema.String,
  answeredAt: Schema.Int,
});
export type QuizAnswerRow = typeof QuizAnswerRow.Type;

const StoredRow = Schema.Struct({
  userId: UserId,
  pack: Schema.String,
  version: Schema.Int,
  pairId: Schema.NullOr(PairId),
  answers: Schema.fromJsonString(Answers),
  answeredAt: EpochMillis,
});

const decodeRows = Schema.decodeUnknownEffect(Schema.Array(StoredRow));
const encodeAnswers = Schema.encodeSync(Schema.fromJsonString(Answers));

// A storage error can quote bound values, the answers among them, so nothing survives this.
const unavailable = (cause: unknown) =>
  new QuizUnavailable({ reason: "directory-unavailable", cause });

const guarded = <A, E>(effect: Effect.Effect<A, E>) => Effect.mapError(effect, unavailable);

const decoded = (rows: unknown): Effect.Effect<ReadonlyArray<StoredQuizAnswers>, QuizUnavailable> =>
  decodeRows(rows).pipe(
    Effect.mapError((cause) => new QuizUnavailable({ reason: "row-unreadable", cause })),
  );

const makeQuizRepository = (db: DirectoryDatabase): QuizRepository["Service"] =>
  QuizRepository.of(
    spanMethods("QuizRepository", {
      answersOf: (users, pack) =>
        guarded(
          db
            .select()
            .from(quizAnswers)
            .where(and(inArray(quizAnswers.userId, [...users]), eq(quizAnswers.pack, pack))),
        ).pipe(Effect.flatMap(decoded)),
      allAnswersOf: (users) =>
        guarded(
          db
            .select()
            .from(quizAnswers)
            .where(inArray(quizAnswers.userId, [...users])),
        ).pipe(Effect.flatMap(decoded)),
      save: (stored) => {
        const values = {
          userId: stored.userId,
          pack: stored.pack,
          version: stored.version,
          pairId: stored.pairId,
          answers: encodeAnswers(stored.answers),
          answeredAt: stored.answeredAt,
        };
        return guarded(
          db
            .insert(quizAnswers)
            .values(values)
            .onConflictDoUpdate({ target: [quizAnswers.userId, quizAnswers.pack], set: values }),
        ).pipe(Effect.asVoid);
      },
      remove: (users, pack) =>
        guarded(
          db
            .delete(quizAnswers)
            .where(and(inArray(quizAnswers.userId, [...users]), eq(quizAnswers.pack, pack))),
        ).pipe(Effect.asVoid),
    }),
  );

/** Build it once per request. */
export const QuizRepositoryLive = (binding: D1Database): Layer.Layer<QuizRepository> =>
  Layer.effect(QuizRepository, Effect.map(openDirectoryDatabase(binding), makeQuizRepository));
