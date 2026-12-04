import { Effect, Layer } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import { QuizRepository, type StoredQuizAnswers } from "../src/quiz-repository.ts";

/** Keyed by user and pack, as the D1 table is. */
export const inMemoryQuizRepository = (): Layer.Layer<QuizRepository> => {
  const rows = new Map<string, StoredQuizAnswers>();
  const keyOf = (userId: UserId, pack: string) => `${userId}/${pack}`;
  return Layer.succeed(QuizRepository, {
    answersOf: (users, pack) =>
      Effect.sync(() =>
        [...rows.values()].filter((row) => row.pack === pack && users.includes(row.userId)),
      ),
    allAnswersOf: (users) =>
      Effect.sync(() => [...rows.values()].filter((row) => users.includes(row.userId))),
    save: (stored) => Effect.sync(() => void rows.set(keyOf(stored.userId, stored.pack), stored)),
    remove: (users, pack) =>
      Effect.sync(() => {
        for (const userId of users) rows.delete(keyOf(userId, pack));
      }),
  });
};
