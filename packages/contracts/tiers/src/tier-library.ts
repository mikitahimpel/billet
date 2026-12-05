import { Schema } from "effect";
import {
  CardEmoji,
  CardId,
  CardWord,
  type TierCard,
  TierCard as TierCardSchema,
} from "./tier-card.ts";
import { tierThemes } from "./tier-themes.ts";

/** A shelf of the card library: cards to tick when making an own theme. */
export const LibraryCategory = Schema.Struct({
  id: CardId,
  title: Schema.String,
  /** Lowercase words a theme's name may share with the shelf, for "Suggested". */
  keywords: Schema.Array(Schema.String),
  cards: Schema.Array(
    Schema.Struct({
      id: CardId,
      word: CardWord,
      picture: Schema.Struct({ kind: Schema.Literal("emoji"), emoji: CardEmoji }),
    }),
  ),
});
export type LibraryCategory = typeof LibraryCategory.Type;

/** A ready theme with its cards, for "Make it yours". */
export const LibraryTemplate = Schema.Struct({
  slug: CardId,
  title: Schema.String,
  emoji: CardEmoji,
  cards: Schema.Array(TierCardSchema),
});
export type LibraryTemplate = typeof LibraryTemplate.Type;

/**
 * `GET /v1/tiers/library`. It ships with the code, like the ready themes. `templates` is every
 * ready theme with its cards; making one yours needs Plus, whatever its pack.
 */
export const TierLibrary = Schema.Struct({
  categories: Schema.Array(LibraryCategory),
  templates: Schema.Array(LibraryTemplate),
});
export type TierLibrary = typeof TierLibrary.Type;

const cardId = (word: string): string =>
  word
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");

const category = (
  id: string,
  title: string,
  keywords: ReadonlyArray<string>,
  words: ReadonlyArray<readonly [string, string]>,
): LibraryCategory => ({
  id,
  title,
  keywords,
  cards: words.map(([word, emoji]) => ({
    id: cardId(word),
    word,
    picture: { kind: "emoji", emoji },
  })),
});

/**
 * Our words and system emoji only, with the topic bans of docs/web-flows.md. A card id is unique
 * across the whole library, so a theme made from several shelves never repeats one.
 */
export const tierLibrary: TierLibrary = {
  templates: tierThemes.map(({ slug, title, emoji, cards }) => ({ slug, title, emoji, cards })),
  categories: [
    category(
      "food",
      "Food",
      ["food", "dinner", "dinners", "lunch", "eat", "eating", "meal", "meals", "cook", "snack"],
      [
        ["Pizza", "🍕"],
        ["Ramen", "🍜"],
        ["Tacos", "🌮"],
        ["Sushi", "🍣"],
        ["Curry", "🍛"],
        ["Burgers", "🍔"],
        ["Pasta", "🍝"],
        ["Salad", "🥗"],
        ["Dumplings", "🥟"],
        ["Soup", "🍲"],
        ["Pancakes", "🥞"],
        ["Croissant", "🥐"],
        ["Ice cream", "🍦"],
        ["Popcorn", "🍿"],
        ["Cheese", "🧀"],
        ["Chocolate", "🍫"],
        ["Fruit", "🍓"],
        ["Bagel", "🥯"],
      ],
    ),
    category(
      "going-out",
      "Going out",
      ["out", "date", "dates", "evening", "night", "weekend", "fun", "city"],
      [
        ["Cinema", "🎬"],
        ["Museum", "🖼️"],
        ["Concert", "🎵"],
        ["Bowling", "🎳"],
        ["Café", "☕"],
        ["Restaurant", "🍽️"],
        ["Theatre", "🎭"],
        ["Picnic", "🧺"],
        ["Long walk", "🚶"],
        ["Bike ride", "🚲"],
        ["Market", "🛍️"],
        ["Park", "🌳"],
        ["Zoo", "🦒"],
        ["Swimming", "🏊"],
        ["Karaoke", "🎤"],
        ["Mini golf", "⛳"],
      ],
    ),
    category(
      "at-home",
      "At home",
      ["home", "house", "in", "cosy", "cozy", "sunday", "rainy", "chores", "evening"],
      [
        ["Film night", "📺"],
        ["Board games", "🎲"],
        ["Cooking together", "🧑‍🍳"],
        ["Reading", "📚"],
        ["Bath", "🛁"],
        ["Puzzle", "🧩"],
        ["Music", "🎶"],
        ["Baking", "🧁"],
        ["Plants", "🪴"],
        ["Tidying", "🧹"],
        ["Dishes", "🍽️"],
        ["Laundry", "🧺"],
        ["Early night", "😴"],
        ["Video games", "🎮"],
        ["Drawing", "🎨"],
        ["Doing nothing", "🛋️"],
      ],
    ),
    category(
      "trips",
      "Trips",
      ["trip", "trips", "travel", "holiday", "holidays", "vacation", "places", "away", "summer"],
      [
        ["Beach", "🏖️"],
        ["Mountains", "⛰️"],
        ["Big city", "🏙️"],
        ["Countryside", "🌾"],
        ["Lake", "🛶"],
        ["Island", "🏝️"],
        ["Road trip", "🚗"],
        ["Camping", "🏕️"],
        ["Old town", "🏰"],
        ["Snow", "🏔️"],
        ["Train journey", "🚆"],
        ["Spa hotel", "🧖"],
        ["Boat trip", "⛵"],
        ["Festival", "🎪"],
        ["Hiking", "🥾"],
        ["Staying in", "🏡"],
      ],
    ),
    category(
      "little-things",
      "Little things",
      ["little", "small", "things", "gift", "gifts", "surprise", "everyday", "habits"],
      [
        ["Handwritten note", "✉️"],
        ["Flowers", "💐"],
        ["Breakfast in bed", "🥐"],
        ["Morning coffee", "☕"],
        ["A playlist", "🎧"],
        ["Photo album", "📷"],
        ["Plant", "🌱"],
        ["Book", "📖"],
        ["Socks", "🧦"],
        ["Candles", "🕯️"],
        ["Back rub", "💆"],
        ["Hot chocolate", "☕"],
        ["Blanket", "🛏️"],
        ["Good morning text", "💬"],
        ["Homemade card", "💌"],
        ["Sunset", "🌇"],
      ],
    ),
    category(
      "seasons",
      "Seasons",
      ["season", "seasons", "weather", "spring", "summer", "autumn", "winter", "year"],
      [
        ["Spring", "🌸"],
        ["Summer", "☀️"],
        ["Autumn", "🍂"],
        ["Winter", "❄️"],
        ["Rain", "🌧️"],
        ["Thunder", "⛈️"],
        ["Fog", "🌫️"],
        ["Heatwave", "🥵"],
        ["First frost", "🧊"],
        ["Windy", "🌬️"],
        ["Rainbow", "🌈"],
        ["Snow day", "☃️"],
        ["Long evenings", "🌆"],
        ["Fireworks", "🎆"],
        ["Leaves", "🍁"],
        ["Stars", "✨"],
      ],
    ),
  ],
};

/** Every library card by id. */
export const libraryCards: ReadonlyMap<string, TierCard> = new Map(
  tierLibrary.categories.flatMap(({ cards }) => cards.map((card) => [card.id, card] as const)),
);

/**
 * The shelves "Suggested" draws from: those sharing a word with the theme's name, the best match
 * first. None when no word matches.
 */
export const suggestedCategories = (name: string): ReadonlyArray<string> => {
  const words = name
    .toLowerCase()
    .split(/[^a-z]+/)
    .filter(Boolean);
  return tierLibrary.categories
    .map(({ id, keywords }) => ({
      id,
      score: words.filter((word) => keywords.includes(word)).length,
    }))
    .filter(({ score }) => score > 0)
    .toSorted((a, b) => b.score - a.score)
    .map(({ id }) => id);
};
