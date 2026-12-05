import {
  type CardId,
  type Guesses,
  guessesPerGame,
  type Ranking,
  type TierCard,
  type TierRow,
  tierRows,
} from "./tier-card.ts";

/** Rows apart before two placements count as "furthest apart": next-door rows are close. */
export const furthestMinimumDistance = 2;
/** At most this many cards are named as furthest apart, so the result stays a short list. */
export const furthestShown = 3;

const indexOf = (row: TierRow): number => tierRows.indexOf(row);

/** Whether `ranking` places every card of `cards` once and nothing else. */
export const rankingFits = (ranking: Ranking, cards: ReadonlyArray<CardId>): boolean => {
  const placed = Object.keys(ranking);
  return placed.length === cards.length && cards.every((card) => card in ranking);
};

/** Whether each guess is on one of the game's guess cards, each card at most once. */
export const guessesFit = (guesses: Guesses, guessCards: ReadonlyArray<CardId>): boolean => {
  const cards = guesses.map(({ card }) => card);
  return new Set(cards).size === cards.length && cards.every((card) => guessCards.includes(card));
};

/** FNV-1a over the string's UTF-16 units: a stable seed from a game id. */
const seedOf = (text: string): number => {
  let hash = 0x811c9dc5;
  for (let index = 0; index < text.length; index += 1) {
    hash ^= text.charCodeAt(index);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash;
};

/** mulberry32: small, fast and the same on every runtime. */
const randomFrom = (seed: number) => {
  let state = seed;
  return (): number => {
    state = (state + 0x6d2b79f5) >>> 0;
    let mixed = Math.imul(state ^ (state >>> 15), 1 | state);
    mixed = (mixed + Math.imul(mixed ^ (mixed >>> 7), 61 | mixed)) ^ mixed;
    return ((mixed ^ (mixed >>> 14)) >>> 0) / 4294967296;
  };
};

/** The three cards both partners guess about in one game: the same for both, chosen by its id. */
export const guessCardsOf = (
  gameId: string,
  cards: ReadonlyArray<CardId>,
): ReadonlyArray<CardId> => {
  const random = randomFrom(seedOf(gameId));
  const shuffled = [...cards];
  for (let index = shuffled.length - 1; index > 0; index -= 1) {
    const other = Math.floor(random() * (index + 1));
    const kept = shuffled[index] as CardId;
    shuffled[index] = shuffled[other] as CardId;
    shuffled[other] = kept;
  }
  return shuffled.slice(0, guessesPerGame);
};

/** The cards both put in the same row, in the order of `cards`. */
export const sameRow = (
  cards: ReadonlyArray<CardId>,
  mine: Ranking,
  partner: Ranking,
): ReadonlyArray<CardId> => cards.filter((card) => mine[card] === partner[card]);

/**
 * Up to three cards whose rows differ by two or more, widest first; a tie keeps the order of
 * `cards`.
 */
export const furthestApart = (
  cards: ReadonlyArray<CardId>,
  mine: Ranking,
  partner: Ranking,
): ReadonlyArray<CardId> =>
  cards
    .flatMap((card, position) => {
      const a = mine[card];
      const b = partner[card];
      if (a === undefined || b === undefined) return [];
      const distance = Math.abs(indexOf(a) - indexOf(b));
      return distance >= furthestMinimumDistance ? [{ card, distance, position }] : [];
    })
    .toSorted((x, y) => y.distance - x.distance || x.position - y.position)
    .slice(0, furthestShown)
    .map(({ card }) => card);

export interface GuessResult {
  readonly card: CardId;
  readonly guessed: TierRow;
  readonly actual: TierRow;
  readonly right: boolean;
}

/** How one partner's guesses went against the other's list. */
export const guessResults = (guesses: Guesses, actual: Ranking): ReadonlyArray<GuessResult> =>
  guesses.flatMap(({ card, row }) => {
    const placed = actual[card];
    return placed === undefined
      ? []
      : [{ card, guessed: row, actual: placed, right: placed === row }];
  });

/**
 * Where "make one together" starts: each card in the row between both partners', rounded towards
 * the higher row (S is highest).
 */
export const middleRanking = (
  cards: ReadonlyArray<CardId>,
  mine: Ranking,
  partner: Ranking,
): Ranking =>
  Object.fromEntries(
    cards.flatMap((card) => {
      const a = mine[card];
      const b = partner[card];
      if (a === undefined || b === undefined) return [];
      const middle = Math.floor((indexOf(a) + indexOf(b)) / 2);
      return [[card, tierRows[middle] as TierRow]];
    }),
  );

/**
 * Whether an own theme's cards can be kept: distinct ids, and each picture an emoji or one of the
 * pair's photos. Counts and lengths are the request schema's; whose photo it is, the server's.
 */
export const ownCardsFit = (cards: ReadonlyArray<TierCard>): boolean => {
  const ids = cards.map(({ id }) => id);
  const picturesFit = cards.every(
    ({ picture }) => picture === undefined || picture.kind === "emoji" || picture.source === "pair",
  );
  return new Set(ids).size === ids.length && picturesFit;
};

/** The media keys of an own theme's photos, for the server to check they are the pair's. */
export const photosOf = (cards: ReadonlyArray<TierCard>): ReadonlyArray<string> =>
  cards.flatMap(({ picture }) =>
    picture !== undefined && picture.kind === "image" && picture.source === "pair"
      ? [picture.image]
      : [],
  );
