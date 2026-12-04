import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { maxCardWordLength, type Ranking } from "../src/tier-card.ts";
import {
  furthestApart,
  guessCardsOf,
  guessesFit,
  guessResults,
  middleRanking,
  rankingFits,
  sameRow,
} from "../src/tier-rules.ts";
import { packOf, TierTheme, tierThemes, themePacks } from "../src/tier-themes.ts";

const cards = ["pizza", "ramen", "tacos", "sushi", "curry"];
const mine: Ranking = { pizza: "s", ramen: "a", tacos: "b", sushi: "d", curry: "c" };
const partner: Ranking = { pizza: "s", ramen: "d", tacos: "b", sushi: "a", curry: "a" };

describe("tier rules", () => {
  it("accepts a ranking with every card once, and nothing else", () => {
    expect(rankingFits(mine, cards)).toBe(true);
    expect(rankingFits({ pizza: "s" }, cards)).toBe(false);
    expect(rankingFits({ ...mine, extra: "a" }, cards)).toBe(false);
  });

  it("accepts guesses only on the game's guess cards, each once", () => {
    expect(guessesFit([{ card: "pizza", row: "s" }], ["pizza", "ramen", "tacos"])).toBe(true);
    expect(guessesFit([{ card: "curry", row: "s" }], ["pizza", "ramen", "tacos"])).toBe(false);
    expect(
      guessesFit(
        [
          { card: "pizza", row: "s" },
          { card: "pizza", row: "a" },
        ],
        ["pizza", "ramen", "tacos"],
      ),
    ).toBe(false);
    expect(guessesFit([], ["pizza"])).toBe(true);
  });

  it("picks the same three guess cards for a game id, and others for another", () => {
    const first = guessCardsOf("game-1", cards);
    expect(first).toHaveLength(3);
    expect(new Set(first).size).toBe(3);
    expect(guessCardsOf("game-1", cards)).toEqual(first);
    const many = new Set(
      Array.from({ length: 20 }, (_, n) => guessCardsOf(`game-${n}`, cards).join()),
    );
    expect(many.size).toBeGreaterThan(1);
  });

  it("names the cards in the same row, in the theme's order", () => {
    expect(sameRow(cards, mine, partner)).toEqual(["pizza", "tacos"]);
  });

  it("names up to three cards two or more rows apart, widest first", () => {
    expect(furthestApart(cards, mine, partner)).toEqual(["ramen", "sushi", "curry"]);
    expect(furthestApart(cards, mine, mine)).toEqual([]);
  });

  it("scores guesses against the other's list", () => {
    expect(
      guessResults(
        [
          { card: "ramen", row: "d" },
          { card: "pizza", row: "a" },
        ],
        partner,
      ),
    ).toEqual([
      { card: "ramen", guessed: "d", actual: "d", right: true },
      { card: "pizza", guessed: "a", actual: "s", right: false },
    ]);
  });

  it("starts the shared list between both rows, rounded towards the top", () => {
    expect(middleRanking(cards, mine, partner)).toEqual({
      pizza: "s",
      ramen: "b",
      tacos: "b",
      sushi: "b",
      curry: "b",
    });
  });
});

describe("ready themes", () => {
  it("are valid themes of twelve cards, with unique slugs and card ids", () => {
    const slugs = tierThemes.map(({ slug }) => slug);
    expect(new Set(slugs).size).toBe(slugs.length);
    for (const theme of tierThemes) {
      expect(Schema.decodeUnknownSync(TierTheme)(theme)).toEqual(theme);
      expect(theme.cards).toHaveLength(12);
      const ids = theme.cards.map(({ id }) => id);
      expect(new Set(ids).size).toBe(ids.length);
      for (const card of theme.cards) {
        expect(card.word.length).toBeLessThanOrEqual(maxCardWordLength);
        expect(card.picture?.kind).toBe("emoji");
      }
      expect(packOf(theme.pack)).toBeDefined();
    }
  });

  it("give the free game a starter pack with at least three themes", () => {
    const starter = themePacks.filter(({ access }) => access === "starter").map(({ id }) => id);
    expect(tierThemes.filter(({ pack }) => starter.includes(pack)).length).toBeGreaterThanOrEqual(
      3,
    );
  });

  it("keep clear of the banned topics", () => {
    const banned =
      /\b(sex|god|church|pray|vote|party politics|debt|drunk|drugs|gun|kill|diet|weight)\b/i;
    for (const theme of tierThemes) {
      expect(theme.title).not.toMatch(banned);
      for (const card of theme.cards) expect(card.word).not.toMatch(banned);
    }
  });
});
