import { Schema } from "effect";

/** The five rows, top first. Shown as letters, never as "best" or "worst". */
export const TierRow = Schema.Literals(["s", "a", "b", "c", "d"]);
export type TierRow = typeof TierRow.Type;

export const tierRows: ReadonlyArray<TierRow> = TierRow.literals;

/** Lowercase letters, digits and hyphens, a letter or digit first: `pizza`, `long-walk`. */
export const CardId = Schema.String.check(
  Schema.isPattern(/^[a-z0-9][a-z0-9-]*$/),
  Schema.isMaxLength(40),
);
export type CardId = typeof CardId.Type;

export const maxCardWordLength = 24;

/** An own theme's name, as its cards' words. */
export const maxThemeTitleLength = 24;
export const minOwnThemeCards = 4;
export const maxOwnThemeCards = 20;

/** What a card says. Our words or the pair's own; the server never reads them. */
export const CardWord = Schema.String.check(
  Schema.isMinLength(1),
  Schema.isMaxLength(maxCardWordLength),
);
export type CardWord = typeof CardWord.Type;

/** One system emoji. Its length bounds a sequence (a flag, a family), not one character. */
export const CardEmoji = Schema.String.check(Schema.isMinLength(1), Schema.isMaxLength(16));
export type CardEmoji = typeof CardEmoji.Type;

/**
 * Where an image comes from: `ourio` is our own artwork, `pair` a photo the pair took (Plus),
 * `licensed` a picture under a licence that asks for a credit. Third-party posters and logos are
 * never one (docs/tier-lists.md#rules).
 */
export const ImageSource = Schema.Literals(["ourio", "pair", "licensed"]);
export type ImageSource = typeof ImageSource.Type;

/**
 * A card's picture. Release 1 has `emoji` only. An `image` carries its source and, where the
 * licence asks for one, the credit line shown under it. An app that does not know a kind shows
 * the card's word alone.
 */
export const CardPicture = Schema.Union([
  Schema.Struct({ kind: Schema.Literal("emoji"), emoji: CardEmoji }),
  Schema.Struct({
    kind: Schema.Literal("image"),
    /** An art id for `ourio`, a media key for `pair`, a library id for `licensed`. */
    image: Schema.String.check(Schema.isMinLength(1), Schema.isMaxLength(200)),
    source: ImageSource,
    attribution: Schema.NullOr(Schema.String.check(Schema.isMaxLength(200))),
  }),
]);
export type CardPicture = typeof CardPicture.Type;

export const TierCard = Schema.Struct({
  id: CardId,
  word: CardWord,
  picture: Schema.optionalKey(CardPicture),
});
export type TierCard = typeof TierCard.Type;

/** Every card of a game once, each in one row. */
export const Ranking = Schema.Record(CardId, TierRow);
export type Ranking = typeof Ranking.Type;

export const guessesPerGame = 3;

/** Where one partner thinks the other put a card. */
export const TierGuess = Schema.Struct({ card: CardId, row: TierRow });
export type TierGuess = typeof TierGuess.Type;

export const Guesses = Schema.Array(TierGuess).check(Schema.isMaxLength(guessesPerGame));
export type Guesses = typeof Guesses.Type;
