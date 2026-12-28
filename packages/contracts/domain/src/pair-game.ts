import { Schema } from "effect";
import { EpochMillis, UserId } from "./ids.ts";

/**
 * Which game. A phone ignores rounds of a kind it does not know. `kitchen` is the pair's table of
 * dishes (docs/kitchen-cooking.md): one long round, `table-<k>`.
 */
export const PairGameKind = Schema.Literals(["sudoku", "shelf", "keys", "checkers", "kitchen"]);
export type PairGameKind = typeof PairGameKind.Type;

/**
 * Made by the phone from the puzzle's seed and level, e.g. `s-e-3f2a9c01d4b7e6a0`: lowercase
 * letters, digits and hyphens, a letter or digit first, at most 40. The server stores no board.
 */
export const PairGameRoundId = Schema.String.check(
  Schema.isPattern(/^[a-z0-9][a-z0-9-]*$/),
  Schema.isMaxLength(40),
).pipe(Schema.brand("PairGameRoundId"));
export type PairGameRoundId = typeof PairGameRoundId.Type;

/** Made once by the phone for each move and repeated on every retry. Shaped as a round id. */
export const PairGameMoveId = Schema.String.check(
  Schema.isPattern(/^[a-z0-9][a-z0-9-]*$/),
  Schema.isMaxLength(40),
).pipe(Schema.brand("PairGameMoveId"));
export type PairGameMoveId = typeof PairGameMoveId.Type;

/**
 * `start` opens a new round, which becomes the game's current one. `set`/`clear`: a digit in a
 * cell. `mark`/`unmark`: a pencil mark. `place`/`lift`: a piece on the shelf; in checkers `place`
 * is one step of a piece. In the kitchen `place` serves a dish and `set` tastes one.
 */
export const PairGameMoveKind = Schema.Literals([
  "start",
  "set",
  "clear",
  "mark",
  "unmark",
  "place",
  "lift",
]);
export type PairGameMoveKind = typeof PairGameMoveKind.Type;

/** Up to 4 small integers whose meaning is the game's: `set` is `[cell, digit]`, `place` is
 * `[piece, x, y, turns]` on the shelf and `[from, to]` in checkers. In the kitchen `place` is
 * `[recipe, stars, burnt, garnish]` and `set` is `[n, reaction]`. */
export const PairGameArgs = Schema.Array(
  Schema.Int.check(Schema.isBetween({ minimum: -1, maximum: 9999 })),
).check(Schema.isMaxLength(4));
export type PairGameArgs = typeof PairGameArgs.Type;

/** `n`: the move's place in its round, from 1, given by the room. `by`: the member who made it. */
export const PairGameMove = Schema.Struct({
  id: PairGameMoveId,
  n: Schema.Int.check(Schema.isGreaterThanOrEqualTo(1)),
  by: UserId,
  kind: PairGameMoveKind,
  args: PairGameArgs,
  at: EpochMillis,
});
export type PairGameMove = typeof PairGameMove.Type;

/** A round and every move in it, oldest first. */
export const PairGameRound = Schema.Struct({
  game: PairGameKind,
  round: PairGameRoundId,
  moves: Schema.Array(PairGameMove),
});
export type PairGameRound = typeof PairGameRound.Type;
