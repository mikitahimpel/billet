import { Effect, Layer } from "effect";
import { type PlayFreeRow, PlayFreeStore } from "../src/play.ts";

/** An in-memory `PlayFreeStore` that keeps the first row of each game, as the table does. */
export const memoryPlayFree = () => {
  let rows: ReadonlyArray<PlayFreeRow> = [];
  const layer = Layer.succeed(PlayFreeStore, {
    all: Effect.sync(() => rows),
    put: (row) =>
      Effect.sync(() => {
        if (!rows.some((kept) => kept.game === row.game)) rows = [...rows, row];
      }),
    forget: Effect.sync(() => void (rows = [])),
  });
  return { layer, rows: () => rows };
};
