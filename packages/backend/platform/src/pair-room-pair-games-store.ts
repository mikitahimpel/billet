import { eq } from "drizzle-orm";
import { Effect, Layer, Option, Schema } from "effect";
import { PairGameArgs } from "@billet/contracts-domain/pair-game";
import { PairGameRow, PairGamesStore } from "@billet/backend-pair-room/pair-games";
import { RoomDb } from "./pair-room-sqlite-store.ts";
import { pairGameMoves } from "./room-schema.ts";

const decodeRow = Schema.decodeUnknownOption(
  Schema.Struct({ ...PairGameRow.fields, args: Schema.fromJsonString(PairGameArgs) }),
);
const encodeArgs = Schema.encodeSync(Schema.fromJsonString(PairGameArgs));

/** `PairGamesStore` on the room's own SQLite. A row this code cannot read is left out. */
export const SqlitePairGamesStore = Layer.effect(
  PairGamesStore,
  Effect.gen(function* () {
    const db = yield* RoomDb;
    const valuesOf = (row: PairGameRow) => ({ ...row, args: encodeArgs(row.args) });
    return PairGamesStore.of({
      all: db
        .select()
        .from(pairGameMoves)
        .pipe(
          Effect.map((rows) => rows.flatMap((row) => Option.toArray(decodeRow(row)))),
          Effect.orDie,
        ),
      start: (row) =>
        db
          .transaction((tx) =>
            Effect.gen(function* () {
              yield* tx.delete(pairGameMoves).where(eq(pairGameMoves.game, row.game));
              yield* tx.insert(pairGameMoves).values(valuesOf(row));
            }),
          )
          .pipe(Effect.asVoid, Effect.orDie),
      append: (row) =>
        db
          .insert(pairGameMoves)
          .values(valuesOf(row))
          .onConflictDoNothing()
          .pipe(Effect.asVoid, Effect.orDie),
      forget: db.delete(pairGameMoves).pipe(Effect.asVoid, Effect.orDie),
    });
  }),
);
