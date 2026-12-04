import { Effect, Layer, Ref } from "effect";
import {
  type StoredTierGame,
  type StoredTierList,
  TiersRepository,
} from "../src/tiers-repository.ts";

export interface TiersTables {
  readonly games: ReadonlyArray<StoredTierGame>;
  readonly lists: ReadonlyArray<StoredTierList>;
}

/** The tables in a `Ref`, so a test can read what was kept. */
export const inMemoryTiersRepository = (tables: Ref.Ref<TiersTables>) =>
  Layer.succeed(TiersRepository, {
    gamesOf: (pairId) =>
      Ref.get(tables).pipe(Effect.map(({ games }) => games.filter((g) => g.pairId === pairId))),
    listsOf: (ids) =>
      Ref.get(tables).pipe(Effect.map(({ lists }) => lists.filter((l) => ids.includes(l.gameId)))),
    insertGame: (game) => Ref.update(tables, (t) => ({ ...t, games: [...t.games, game] })),
    saveList: (list) =>
      Ref.update(tables, (t) => ({
        ...t,
        lists: [
          ...t.lists.filter((l) => !(l.gameId === list.gameId && l.userId === list.userId)),
          list,
        ],
      })),
    open: (id, at) =>
      Ref.update(tables, (t) => ({
        ...t,
        games: t.games.map((g) =>
          g.id === id && g.openedAt === null ? { ...g, openedAt: at } : g,
        ),
      })),
    removeGame: (id) =>
      Ref.update(tables, (t) => ({
        games: t.games.filter((g) => g.id !== id),
        lists: t.lists.filter((l) => l.gameId !== id),
      })),
    forgetPairs: (pairs) =>
      Ref.update(tables, (t) => {
        const gone = new Set(t.games.filter((g) => pairs.includes(g.pairId)).map((g) => g.id));
        return {
          games: t.games.filter((g) => !gone.has(g.id)),
          lists: t.lists.filter((l) => !gone.has(l.gameId)),
        };
      }),
  });
