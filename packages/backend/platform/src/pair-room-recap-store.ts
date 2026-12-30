import { asc, gte } from "drizzle-orm";
import { Effect, Layer, Option, Schema } from "effect";
import { LocalDay } from "@billet/contracts-domain/coins";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import { PairGameKind } from "@billet/contracts-domain/pair-game";
import { RecapStore } from "@billet/backend-pair-room/recap";
import { activityFrom, RoomDb } from "./pair-room-sqlite-store.ts";
import { activity, guessAnswers, pairGameMoves } from "./room-schema.ts";

const decodeAnswer = Schema.decodeUnknownOption(
  Schema.Struct({ day: LocalDay, member: UserId, at: EpochMillis }),
);
const decodeMove = Schema.decodeUnknownOption(
  Schema.Struct({ game: PairGameKind, round: Schema.String, member: UserId, at: EpochMillis }),
);

/** Reads only the columns a recap counts: never a note's body, an answer or a board. */
export const SqliteRecapStore = Layer.effect(
  RecapStore,
  Effect.gen(function* () {
    const db = yield* RoomDb;
    return RecapStore.of({
      since: (at) =>
        Effect.gen(function* () {
          const activityRows = yield* db
            .select()
            .from(activity)
            .where(gte(activity.at, at))
            .orderBy(asc(activity.at));
          const answerRows = yield* db
            .select({ day: guessAnswers.day, member: guessAnswers.member, at: guessAnswers.at })
            .from(guessAnswers)
            .where(gte(guessAnswers.at, at));
          const moveRows = yield* db
            .select({
              game: pairGameMoves.game,
              round: pairGameMoves.round,
              member: pairGameMoves.member,
              at: pairGameMoves.at,
            })
            .from(pairGameMoves)
            .where(gte(pairGameMoves.at, at));
          // A row this code cannot read, such as one a newer build wrote, is left out.
          return {
            activity: activityRows.flatMap((row) => Option.toArray(activityFrom(row))),
            guessAnswers: answerRows.flatMap((row) => Option.toArray(decodeAnswer(row))),
            gameMoves: moveRows.flatMap((row) => Option.toArray(decodeMove(row))),
          };
        }).pipe(Effect.orDie),
    });
  }),
);
