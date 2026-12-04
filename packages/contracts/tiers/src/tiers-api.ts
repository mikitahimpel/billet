import { Schema } from "effect";
import { CardEmoji, CardId, Guesses, Ranking, TierCard, TierRow } from "./tier-card.ts";
import { PackAccess, ThemePackId, ThemeSlug } from "./tier-themes.ts";

/**
 * What the app reads and sends for tier lists (docs/tier-lists.md#data-and-routes). Every route
 * answers 404 while the `tier-lists` flag is off for the caller; app 1.0 never calls one. Answers
 * are from the caller's side: `me` and `partner`, never an account id.
 */

export const TierGameId = Schema.String.check(
  Schema.isPattern(/^[a-z0-9][a-z0-9-]*$/),
  Schema.isMaxLength(40),
);
export type TierGameId = typeof TierGameId.Type;

/** `active`: the pair has Plus. `offered`: on sale here, not bought. `closed`: not offered here. */
export const TiersPlus = Schema.Literals(["active", "offered", "closed"]);
export type TiersPlus = typeof TiersPlus.Type;

/**
 * Whether the pair may start a game now. `free`: its one free game, starter themes only. `plus`:
 * any theme. `locked`: the free game is used and the pair has no Plus. `unpaired`: no partner.
 * `busy`: a game is open; finish or drop it first.
 */
export const NewGame = Schema.Literals(["free", "plus", "locked", "unpaired", "busy"]);
export type NewGame = typeof NewGame.Type;

export const Side = Schema.Literals(["me", "partner"]);
export type Side = typeof Side.Type;

/** `ranking` until both lists are in, then `open` for good. */
export const TierGameState = Schema.Literals(["ranking", "open"]);
export type TierGameState = typeof TierGameState.Type;

export const TierProgress = Schema.Literals(["none", "ranked"]);
export type TierProgress = typeof TierProgress.Type;

/** The theme as the game started with it; a later change to the theme doesn't reach the game. */
export const GameTheme = Schema.Struct({
  ref: Schema.String,
  title: Schema.String,
  emoji: CardEmoji,
  cards: Schema.Array(TierCard),
});
export type GameTheme = typeof GameTheme.Type;

export const MyList = Schema.Struct({ ranking: Ranking, guesses: Guesses });
export type MyList = typeof MyList.Type;

export const GuessResult = Schema.Struct({
  card: CardId,
  guessed: TierRow,
  actual: TierRow,
  right: Schema.Boolean,
});
export type GuessResult = typeof GuessResult.Type;

/** Once both lists are in: the partner's list, and what the two have in common. */
export const TierResult = Schema.Struct({
  partner: Ranking,
  sameRow: Schema.Array(CardId),
  furthest: Schema.Array(CardId),
  /** Empty when that side skipped guessing. */
  myGuesses: Schema.Array(GuessResult),
  partnerGuesses: Schema.Array(GuessResult),
});
export type TierResult = typeof TierResult.Type;

export const TierGame = Schema.Struct({
  id: TierGameId,
  theme: GameTheme,
  startedBy: Side,
  startedAt: Schema.Int,
  openedAt: Schema.NullOr(Schema.Int),
  state: TierGameState,
  /** The pair's free game, kept for ever like every other. */
  free: Schema.Boolean,
  guessCards: Schema.Array(CardId),
  mine: Schema.NullOr(MyList),
  partner: TierProgress,
  result: Schema.NullOr(TierResult),
});
export type TierGame = typeof TierGame.Type;

export const TierGameSummary = Schema.Struct({
  id: TierGameId,
  title: Schema.String,
  emoji: CardEmoji,
  openedAt: Schema.Int,
  sameRow: Schema.Int,
  cards: Schema.Int,
});
export type TierGameSummary = typeof TierGameSummary.Type;

export const ThemeEntry = Schema.Struct({
  slug: ThemeSlug,
  title: Schema.String,
  emoji: CardEmoji,
  cards: Schema.Int,
});
export type ThemeEntry = typeof ThemeEntry.Type;

export const PackEntry = Schema.Struct({
  id: ThemePackId,
  title: Schema.String,
  access: PackAccess,
  themes: Schema.Array(ThemeEntry),
});
export type PackEntry = typeof PackEntry.Type;

/** `GET /v1/tiers`. `past` is every finished game, newest first. */
export const TiersHome = Schema.Struct({
  packs: Schema.Array(PackEntry),
  current: Schema.NullOr(TierGame),
  past: Schema.Array(TierGameSummary),
  paired: Schema.Boolean,
  plus: TiersPlus,
  newGame: NewGame,
});
export type TiersHome = typeof TiersHome.Type;

/** `POST /v1/tiers/games`: 409 while a game is open, 403 when the theme or a new game needs Plus. */
export const StartTierGameRequest = Schema.Struct({ theme: ThemeSlug });
export type StartTierGameRequest = typeof StartTierGameRequest.Type;

/** `POST /v1/tiers/lists`: my list and guesses, until both are in; then 409. */
export const SaveTierListRequest = Schema.Struct({
  game: TierGameId,
  ranking: Ranking,
  guesses: Guesses,
});
export type SaveTierListRequest = typeof SaveTierListRequest.Type;

/** `POST /v1/tiers/drop`: the one who started it drops a game that is not open yet. */
export const TierGameRequest = Schema.Struct({ game: TierGameId });
export type TierGameRequest = typeof TierGameRequest.Type;
