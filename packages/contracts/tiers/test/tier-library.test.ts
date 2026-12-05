import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { maxCardWordLength, type TierCard } from "../src/tier-card.ts";
import {
  libraryCards,
  suggestedCategories,
  TierLibrary,
  tierLibrary,
} from "../src/tier-library.ts";
import { ownCardsFit, photosOf } from "../src/tier-rules.ts";
import { tierThemes } from "../src/tier-themes.ts";

const emoji = (id: string): TierCard => ({
  id,
  word: id,
  picture: { kind: "emoji", emoji: "🍕" },
});

const photo = (id: string, source: "pair" | "ourio"): TierCard => ({
  id,
  word: id,
  picture: { kind: "image", image: `pairs/p/notes/${id}.jpg`, source, attribution: null },
});

describe("the card library", () => {
  it("decodes, with the six shelves of the doc", () => {
    expect(Schema.decodeUnknownSync(TierLibrary)(tierLibrary)).toEqual(tierLibrary);
    expect(tierLibrary.categories.map(({ title }) => title)).toEqual([
      "Food",
      "Going out",
      "At home",
      "Trips",
      "Little things",
      "Seasons",
    ]);
  });

  it("offers every ready theme as a template, with its cards", () => {
    expect(tierLibrary.templates.map(({ slug }) => slug)).toEqual(
      tierThemes.map(({ slug }) => slug),
    );
    expect(tierLibrary.templates.every(({ cards }) => cards.length === 12)).toBe(true);
  });

  it("never repeats a card id across shelves", () => {
    const ids = tierLibrary.categories.flatMap(({ cards }) => cards.map(({ id }) => id));
    expect(new Set(ids).size).toBe(ids.length);
    expect(libraryCards.size).toBe(ids.length);
  });

  it("keeps every word short and every shelf large enough for a theme", () => {
    for (const { cards } of tierLibrary.categories) {
      expect(cards.length).toBeGreaterThanOrEqual(12);
      expect(cards.every(({ word }) => word.length <= maxCardWordLength)).toBe(true);
    }
  });

  it("suggests the shelves that share a word with the name, best first", () => {
    expect(suggestedCategories("Weekend breakfasts")).toEqual(["going-out"]);
    expect(suggestedCategories("Summer trips")).toEqual(["trips", "seasons"]);
    expect(suggestedCategories("Qwerty")).toEqual([]);
  });
});

describe("own cards", () => {
  it("take emoji and the pair's photos, with distinct ids", () => {
    expect(ownCardsFit([emoji("a"), photo("b", "pair"), { id: "c", word: "C" }])).toBe(true);
    expect(ownCardsFit([emoji("a"), emoji("a")])).toBe(false);
    expect(ownCardsFit([photo("b", "ourio")])).toBe(false);
  });

  it("name the photos the server must find in the pair's media", () => {
    expect(photosOf([emoji("a"), photo("b", "pair")])).toEqual(["pairs/p/notes/b.jpg"]);
  });
});
