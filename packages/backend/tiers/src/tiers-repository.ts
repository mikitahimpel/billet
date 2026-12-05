import { Context, type Effect } from "effect";
import type { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { CardId, Guesses, Ranking } from "@billet/contracts-tiers/tier-card";
import type { GameTheme, OwnThemeId, TierGameId } from "@billet/contracts-tiers/tiers-api";
import type { TierCard } from "@billet/contracts-tiers/tier-card";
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
  /** The shared list, once made (Plus). */
  readonly together: StoredTogether | null;
}

export interface StoredTogether {
  readonly ranking: Ranking;
  readonly version: number;
  readonly movedBy: UserId;
  readonly movedAt: EpochMillis;
}

/** A theme the pair made. */
export interface StoredOwnTheme {
  readonly id: OwnThemeId;
  readonly pairId: PairId;
  readonly title: string;
  readonly emoji: string;
  readonly cards: ReadonlyArray<TierCard>;
  readonly madeBy: UserId;
  readonly madeAt: EpochMillis;
  readonly version: number;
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
    /**
     * Writes the shared list when the stored one is still at `expected` (0: none yet); false when
     * the other phone saved first.
     */
    readonly saveTogether: (
      game: TierGameId,
      expected: number,
      together: StoredTogether,
    ) => Effect.Effect<boolean, TiersUnavailable>;
    /** The pair's own themes, newest first. */
    readonly themesOf: (
      pairId: PairId,
    ) => Effect.Effect<ReadonlyArray<StoredOwnTheme>, TiersUnavailable>;
    /** Inserts it, or replaces the pair's theme with the same id. */
    readonly saveTheme: (theme: StoredOwnTheme) => Effect.Effect<void, TiersUnavailable>;
    readonly removeTheme: (
      pairId: PairId,
      theme: OwnThemeId,
    ) => Effect.Effect<void, TiersUnavailable>;
    /**
     * Every game, list and own theme of these pairs: the pair ended, or a member deleted their
     * account.
     */
    readonly forgetPairs: (pairs: ReadonlyArray<PairId>) => Effect.Effect<void, TiersUnavailable>;
  }
>()("@billet/backend-tiers/TiersRepository") {}
