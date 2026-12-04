import { Context, type Effect } from "effect";
import type { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { CardId, Guesses, Ranking } from "@billet/contracts-tiers/tier-card";
import type { GameTheme, TierGameId } from "@billet/contracts-tiers/tiers-api";
import type { TiersUnavailable } from "./tiers-error.ts";

/** A game of one pair. It is open once `openedAt` is set; a dropped game is deleted. */
export interface StoredTierGame {
  readonly id: TierGameId;
  readonly pairId: PairId;
  readonly theme: GameTheme;
  readonly startedBy: UserId;
  readonly startedAt: EpochMillis;
  readonly openedAt: EpochMillis | null;
  /** The pair's one free game. */
  readonly free: boolean;
  readonly guessCards: ReadonlyArray<CardId>;
}

/** One partner's list in one game. */
export interface StoredTierList {
  readonly gameId: TierGameId;
  readonly userId: UserId;
  readonly ranking: Ranking;
  readonly guesses: Guesses;
  readonly rankedAt: EpochMillis;
}

/** The module's own tables (docs/tier-lists.md#data-and-routes); games live with their pair. */
export class TiersRepository extends Context.Service<
  TiersRepository,
  {
    /** Every game of the pair, oldest first. */
    readonly gamesOf: (
      pairId: PairId,
    ) => Effect.Effect<ReadonlyArray<StoredTierGame>, TiersUnavailable>;
    readonly listsOf: (
      games: ReadonlyArray<TierGameId>,
    ) => Effect.Effect<ReadonlyArray<StoredTierList>, TiersUnavailable>;
    readonly insertGame: (game: StoredTierGame) => Effect.Effect<void, TiersUnavailable>;
    /** Replaces the user's list in the game. */
    readonly saveList: (list: StoredTierList) => Effect.Effect<void, TiersUnavailable>;
    /** Sets `openedAt` once; a later call keeps the first time. */
    readonly open: (game: TierGameId, at: EpochMillis) => Effect.Effect<void, TiersUnavailable>;
    /** The game and its lists. */
    readonly removeGame: (game: TierGameId) => Effect.Effect<void, TiersUnavailable>;
    /** Every game and list of these pairs: the pair ended, or a member deleted their account. */
    readonly forgetPairs: (pairs: ReadonlyArray<PairId>) => Effect.Effect<void, TiersUnavailable>;
  }
>()("@billet/backend-tiers/TiersRepository") {}
