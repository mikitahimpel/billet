import { Schema } from "effect";
import {
  PairGameArgs,
  PairGameKind,
  PairGameMoveId,
  PairGameMoveKind,
  PairGameRound,
  PairGameRoundId,
} from "@billet/contracts-domain/pair-game";

/** The current round of each game that has one: none, one or both kinds. */
export const PairGamesResponse = Schema.Struct({ rounds: Schema.Array(PairGameRound) });
export type PairGamesResponse = typeof PairGamesResponse.Type;

/**
 * `POST /v1/pair-games/moves`: answers the game's current round after it. The same `id` again
 * changes nothing. A move for a round that is not current is not stored: the answer shows the
 * round the room holds, or `round` with no moves when the game has none.
 */
export const PairGameMoveRequest = Schema.Struct({
  game: PairGameKind,
  round: PairGameRoundId,
  id: PairGameMoveId,
  kind: PairGameMoveKind,
  args: PairGameArgs,
  /**
   * The move ends the mover's turn in a game played by turns, so the room tells the partner it is
   * their move. The phone knows the rules; the room only passes the word on. Not stored.
   */
  handsOver: Schema.optionalKey(Schema.Boolean),
});
export type PairGameMoveRequest = typeof PairGameMoveRequest.Type;
