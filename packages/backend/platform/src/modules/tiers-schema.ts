import { integer, primaryKey, sqliteTable, text } from "drizzle-orm/sqlite-core";
import { users } from "../directory-schema.ts";

// drizzle-kit loads this file in Node, outside the Worker, so it imports nothing but drizzle-orm
// and the directory's tables. Tier lists own these tables (docs/tier-lists.md#data-and-routes);
// removing the module drops them in a migration of its own.

// One game of one pair. `theme` is the theme as the game started (`GameTheme` JSON), so a later
// change to a ready theme never reaches it. Open once `opened_at` is set; a dropped game is
// deleted. Deleted with its pair, and when a member deletes their account.
export const tierGames = sqliteTable("tier_games", {
  id: text("id").primaryKey(),
  pairId: text("pair_id").notNull(),
  theme: text("theme").notNull(),
  startedBy: text("started_by").notNull(),
  startedAt: integer("started_at").notNull(),
  openedAt: integer("opened_at"),
  // 1 for the pair's one free game.
  free: integer("free").notNull(),
  guessCards: text("guess_cards").notNull(),
  // The list both make together (Plus): `Ranking` JSON, null until made. `together_version` rises
  // with every save, so a save from an older one is refused.
  together: text("together"),
  togetherVersion: integer("together_version").notNull().default(0),
  togetherBy: text("together_by"),
  togetherAt: integer("together_at"),
});

// A theme the pair made (Plus): `TierCard[]` JSON, photos as the pair's media keys. Deleted with
// its pair; a game started from it keeps its own copy.
export const tierThemes = sqliteTable("tier_themes", {
  id: text("id").primaryKey(),
  pairId: text("pair_id").notNull(),
  title: text("title").notNull(),
  emoji: text("emoji").notNull(),
  cards: text("cards").notNull(),
  madeBy: text("made_by").notNull(),
  madeAt: integer("made_at").notNull(),
  version: integer("version").notNull(),
});

// One partner's list in one game: `Ranking` and `Guesses` JSON. Goes with its game, and with
// the account.
export const tierLists = sqliteTable(
  "tier_lists",
  {
    gameId: text("game_id")
      .notNull()
      .references(() => tierGames.id, { onDelete: "cascade" }),
    userId: text("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    ranking: text("ranking").notNull(),
    guesses: text("guesses").notNull(),
    rankedAt: integer("ranked_at").notNull(),
  },
  (table) => [primaryKey({ columns: [table.gameId, table.userId] })],
);
