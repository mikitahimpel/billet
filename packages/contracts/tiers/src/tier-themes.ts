import { Schema } from "effect";
import { CardEmoji, CardId, type TierCard, TierCard as TierCardSchema } from "./tier-card.ts";

/** `starter`: a pair's one free game picks from it. `plus`: needs Plus to start. */
export const PackAccess = Schema.Literals(["starter", "plus"]);
export type PackAccess = typeof PackAccess.Type;

export const ThemeSlug = CardId;
export type ThemeSlug = typeof ThemeSlug.Type;

export const ThemePackId = CardId;
export type ThemePackId = typeof ThemePackId.Type;

/** A ready theme. Its version goes up when its cards change; a started game keeps its own cards. */
export const TierTheme = Schema.Struct({
  slug: ThemeSlug,
  version: Schema.Int.check(Schema.isGreaterThanOrEqualTo(1)),
  pack: ThemePackId,
  title: Schema.String.check(Schema.isMinLength(1), Schema.isMaxLength(40)),
  emoji: CardEmoji,
  cards: Schema.Array(TierCardSchema),
});
export type TierTheme = typeof TierTheme.Type;

export interface ThemePack {
  readonly id: ThemePackId;
  readonly title: string;
  readonly access: PackAccess;
}

export const themePacks: ReadonlyArray<ThemePack> = [
  { id: "starter", title: "Starter themes", access: "starter" },
  { id: "more", title: "More themes", access: "plus" },
];

const cardId = (word: string): string =>
  word
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");

const cards = (pairs: ReadonlyArray<readonly [string, string]>): ReadonlyArray<TierCard> =>
  pairs.map(([word, emoji]) => ({ id: cardId(word), word, picture: { kind: "emoji", emoji } }));

const theme = (
  slug: string,
  pack: string,
  title: string,
  emoji: string,
  words: ReadonlyArray<readonly [string, string]>,
): TierTheme => ({ slug, version: 1, pack, title, emoji, cards: cards(words) });

/**
 * Our words and system emoji only; every theme keeps the topic bans of docs/web-flows.md. A slug
 * is never reused for different cards: change the cards and raise the version.
 */
export const tierThemes: ReadonlyArray<TierTheme> = [
  theme("dinners", "starter", "Dinners", "🍽️", [
    ["Pizza", "🍕"],
    ["Ramen", "🍜"],
    ["Tacos", "🌮"],
    ["Sushi", "🍣"],
    ["Curry", "🍛"],
    ["Burgers", "🍔"],
    ["Pasta", "🍝"],
    ["Salad", "🥗"],
    ["Dumplings", "🥟"],
    ["Soup", "🥣"],
    ["Stir-fry", "🥢"],
    ["Breakfast for dinner", "🥞"],
  ]),
  theme("date-ideas", "starter", "Date ideas", "💡", [
    ["Picnic", "🧺"],
    ["Cinema", "🎬"],
    ["Long walk", "🚶"],
    ["Cooking together", "🍳"],
    ["Museum", "🖼️"],
    ["Board games", "🎲"],
    ["Concert", "🎵"],
    ["Stargazing", "🔭"],
    ["Bike ride", "🚲"],
    ["Café", "☕"],
    ["Bowling", "🎳"],
    ["Night in", "🛋️"],
  ]),
  theme("holiday-places", "starter", "Holiday places", "🧳", [
    ["Beach", "🏖️"],
    ["Mountains", "🏔️"],
    ["Big city", "🏙️"],
    ["Countryside", "🌾"],
    ["Lake", "🛶"],
    ["Island", "🏝️"],
    ["Road trip", "🚗"],
    ["Camping", "🏕️"],
    ["Old town", "🏰"],
    ["Desert", "🏜️"],
    ["Snow", "❄️"],
    ["Spa hotel", "🧖"],
  ]),
  theme("chores", "starter", "Chores", "🧹", [
    ["Dishes", "🍽️"],
    ["Laundry", "🧺"],
    ["Hoovering", "🧹"],
    ["Cooking", "🍳"],
    ["Shopping", "🛒"],
    ["Bins", "🗑️"],
    ["Ironing", "👕"],
    ["Bathroom", "🛁"],
    ["Plants", "🪴"],
    ["Making the bed", "🛏️"],
    ["Tidying", "📦"],
    ["Recycling", "♻️"],
  ]),
  theme("evening-kinds", "more", "Evening kinds", "🌙", [
    ["Film night", "🎬"],
    ["Game night", "🎮"],
    ["Takeaway", "🥡"],
    ["Friends over", "🧑‍🤝‍🧑"],
    ["Early night", "😴"],
    ["Bath", "🛁"],
    ["Reading", "📖"],
    ["Walk", "🚶"],
    ["Cooking", "🍳"],
    ["Music", "🎶"],
    ["Puzzle", "🧩"],
    ["Doing nothing", "☁️"],
  ]),
  theme("gifts", "more", "Gifts", "🎁", [
    ["Flowers", "💐"],
    ["Book", "📚"],
    ["Handwritten note", "✉️"],
    ["Trip", "🧳"],
    ["Concert tickets", "🎟️"],
    ["Something homemade", "🧶"],
    ["Jewellery", "💍"],
    ["Plant", "🪴"],
    ["Photo album", "📷"],
    ["Chocolate", "🍫"],
    ["Experience day", "🎈"],
    ["Socks", "🧦"],
  ]),
  theme("breakfasts", "more", "Breakfasts", "🍳", [
    ["Pancakes", "🥞"],
    ["Croissant", "🥐"],
    ["Porridge", "🥣"],
    ["Eggs", "🍳"],
    ["Toast", "🍞"],
    ["Fruit", "🍓"],
    ["Yogurt", "🥛"],
    ["Cereal", "🌾"],
    ["Bagel", "🥯"],
    ["Full breakfast", "🍽️"],
    ["Smoothie", "🥤"],
    ["Skip it", "⏭️"],
  ]),
  theme("seasons-weather", "more", "Seasons and weather", "🌦️", [
    ["Spring", "🌷"],
    ["Summer", "☀️"],
    ["Autumn", "🍂"],
    ["Winter", "⛄"],
    ["Rain", "🌧️"],
    ["Snow", "❄️"],
    ["Thunder", "⛈️"],
    ["Fog", "🌫️"],
    ["Heatwave", "🥵"],
    ["First frost", "🧊"],
    ["Windy", "💨"],
    ["Sunny cold day", "🌤️"],
  ]),
  theme("film-snacks", "more", "Snacks for a film", "🍿", [
    ["Popcorn", "🍿"],
    ["Crisps", "🥔"],
    ["Chocolate", "🍫"],
    ["Nachos", "🧀"],
    ["Ice cream", "🍨"],
    ["Sweets", "🍬"],
    ["Nuts", "🥜"],
    ["Fruit", "🍇"],
    ["Cheese", "🧀"],
    ["Pizza", "🍕"],
    ["Biscuits", "🍪"],
    ["Nothing", "🙅"],
  ]),
];

export const themeOf = (slug: string): TierTheme | undefined =>
  tierThemes.find((candidate) => candidate.slug === slug);

export const packOf = (id: string): ThemePack | undefined =>
  themePacks.find((candidate) => candidate.id === id);
