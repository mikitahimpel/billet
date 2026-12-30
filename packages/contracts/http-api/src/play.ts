import { Schema } from "effect";

/**
 * The games in the chest that are part of Ourio Plus (docs/games-in-room.md#ourio-plus). A pair
 * without Plus plays one whole game of each for free. A phone ignores a game it does not know.
 */
export const PlayGame = Schema.Literals([
  "sudoku",
  "shelf",
  "keys",
  "checkers",
  "mischief",
  "story",
]);
export type PlayGame = typeof PlayGame.Type;

/**
 * `free`: Plus can't be bought by the caller, so nothing is locked and no Plus word shows.
 * `freeGameLeft`: the pair's free game of this one is not used. `plus`: the pair has Plus.
 * `locked`: the free game is used; a new one needs Plus. A game going on always goes on.
 */
export const PlayAccess = Schema.Literals(["free", "freeGameLeft", "plus", "locked"]);
export type PlayAccess = typeof PlayAccess.Type;

/** As the quiz and tier lists: the pair has Plus, may buy it, or can't see it at all. */
export const PlayPlus = Schema.Literals(["active", "offered", "closed"]);
export type PlayPlus = typeof PlayPlus.Type;

export const PlayGameAccess = Schema.Struct({ game: PlayGame, access: PlayAccess });
export type PlayGameAccess = typeof PlayGameAccess.Type;

/** `GET /v1/play`: every Plus game of the chest with its access, in the order of `PlayGame`. */
export const PlayResponse = Schema.Struct({
  plus: PlayPlus,
  games: Schema.Array(PlayGameAccess),
});
export type PlayResponse = typeof PlayResponse.Type;
