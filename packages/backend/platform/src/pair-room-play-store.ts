import { Effect, Layer, Option, Schema } from "effect";
import { PlayFreeRow, PlayFreeStore } from "@billet/backend-pair-room/play";
import { RoomDb } from "./pair-room-sqlite-store.ts";
import { playFree } from "./room-schema.ts";

const decodeRow = Schema.decodeUnknownOption(PlayFreeRow);

/** `PlayFreeStore` on the room's own SQLite. A row this code cannot read is left out. */
export const SqlitePlayFreeStore = Layer.effect(
  PlayFreeStore,
  Effect.gen(function* () {
    const db = yield* RoomDb;
    return PlayFreeStore.of({
      all: db
        .select()
        .from(playFree)
        .pipe(
          Effect.map((rows) => rows.flatMap((row) => Option.toArray(decodeRow(row)))),
          Effect.orDie,
        ),
      put: (row) =>
        db.insert(playFree).values(row).onConflictDoNothing().pipe(Effect.asVoid, Effect.orDie),
      forget: db.delete(playFree).pipe(Effect.asVoid, Effect.orDie),
    });
  }),
);
