import { env } from "cloudflare:workers";
import { Effect, Layer, Schema, Scope } from "effect";
import { beforeEach, describe, expect, it } from "vitest";
import {
  type StoredOwnTheme,
  type StoredTierGame,
  TiersRepository,
} from "@billet/backend-tiers/tiers-repository";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import { themeOf } from "@billet/contracts-tiers/tier-themes";
import { TiersRepositoryLive } from "../src/modules/tiers.ts";
import { resetDirectory } from "./directory-migrations.ts";

const repository = () =>
  Effect.runPromise(
    Effect.gen(function* () {
      const context = yield* Layer.buildWithScope(TiersRepositoryLive(env.DB), yield* Scope.make());
      return context.mapUnsafe.get(TiersRepository.key) as TiersRepository["Service"];
    }),
  );

const user = Schema.decodeSync(UserId);
const at = Schema.decodeSync(EpochMillis);
const leo = user("leo");
const mia = user("mia");
const pairOne = Schema.decodeSync(PairId)("pair-1");
const pairTwo = Schema.decodeSync(PairId)("pair-2");
const dinners = themeOf("dinners")!;

const game = (id: string, pairId: PairId): StoredTierGame => ({
  id,
  pairId,
  theme: { ref: dinners.slug, title: dinners.title, emoji: dinners.emoji, cards: dinners.cards },
  startedBy: leo,
  startedAt: at(1),
  openedAt: null,
  free: true,
  guessCards: ["pizza", "ramen", "tacos"],
  together: null,
});

const ownTheme = (id: string, pairId: PairId, madeAt: number): StoredOwnTheme => ({
  id,
  pairId,
  title: "Brunch",
  emoji: "🥞",
  cards: [
    { id: "eggs", word: "Eggs", picture: { kind: "emoji", emoji: "🍳" } },
    {
      id: "cafe",
      word: "Our cafe",
      picture: {
        kind: "image",
        image: "pairs/pair-1/notes/a.jpg",
        source: "pair",
        attribution: null,
      },
    },
  ],
  madeBy: leo,
  madeAt: at(madeAt),
  version: 1,
});

const ranking = Object.fromEntries(dinners.cards.map(({ id }) => [id, "b" as const]));

beforeEach(async () => {
  await resetDirectory();
  await env.DB.batch(
    [leo, mia].map((id) =>
      env.DB.prepare("INSERT INTO users (id, created_at) VALUES (?, 1)").bind(id),
    ),
  );
});

describe("TiersRepositoryLive", () => {
  it("keeps games and lists, opens a game once, and forgets a pair's games", async () => {
    const tiers = await repository();
    const run = <A, E>(effect: Effect.Effect<A, E>) => Effect.runPromise(effect);
    await run(tiers.insertGame(game("g1", pairOne)));
    await run(tiers.insertGame(game("g2", pairTwo)));
    await run(
      tiers.saveList({
        gameId: "g1",
        userId: leo,
        ranking,
        guesses: [{ card: "pizza", row: "s" }],
        rankedAt: at(2),
      }),
    );
    await run(tiers.saveList({ gameId: "g1", userId: leo, ranking, guesses: [], rankedAt: at(3) }));

    expect(await run(tiers.gamesOf(pairOne))).toEqual([game("g1", pairOne)]);
    expect(await run(tiers.listsOf(["g1"]))).toEqual([
      { gameId: "g1", userId: leo, ranking, guesses: [], rankedAt: 3 },
    ]);

    await run(tiers.open("g1", at(5)));
    await run(tiers.open("g1", at(9)));
    expect((await run(tiers.gamesOf(pairOne)))[0]?.openedAt).toBe(5);

    await run(tiers.forgetPairs([pairOne]));
    expect(await run(tiers.gamesOf(pairOne))).toEqual([]);
    expect(await run(tiers.listsOf(["g1"]))).toEqual([]);
    expect(await run(tiers.gamesOf(pairTwo))).toHaveLength(1);
  });

  it("drops a user's lists with their account", async () => {
    const tiers = await repository();
    await Effect.runPromise(tiers.insertGame(game("g1", pairOne)));
    await Effect.runPromise(
      tiers.saveList({ gameId: "g1", userId: mia, ranking, guesses: [], rankedAt: at(2) }),
    );
    await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(mia).run();
    expect(await Effect.runPromise(tiers.listsOf(["g1"]))).toEqual([]);
  });

  it("saves the shared list only over the version it was read at", async () => {
    const tiers = await repository();
    const run = <A, E>(effect: Effect.Effect<A, E>) => Effect.runPromise(effect);
    await run(tiers.insertGame(game("g1", pairOne)));
    const first = { ranking, version: 1, movedBy: leo, movedAt: at(4) };
    expect(await run(tiers.saveTogether("g1", 0, first))).toBe(true);
    expect(await run(tiers.saveTogether("g1", 0, { ...first, movedBy: mia }))).toBe(false);
    expect((await run(tiers.gamesOf(pairOne)))[0]?.together).toEqual(first);
    const second = { ranking, version: 2, movedBy: mia, movedAt: at(6) };
    expect(await run(tiers.saveTogether("g1", 1, second))).toBe(true);
    expect((await run(tiers.gamesOf(pairOne)))[0]?.together).toEqual(second);
  });

  it("keeps own themes newest first, replaces one in place, and forgets them with the pair", async () => {
    const tiers = await repository();
    const run = <A, E>(effect: Effect.Effect<A, E>) => Effect.runPromise(effect);
    await run(tiers.saveTheme(ownTheme("own-a", pairOne, 1)));
    await run(tiers.saveTheme(ownTheme("own-b", pairOne, 2)));
    await run(tiers.saveTheme(ownTheme("own-c", pairTwo, 3)));
    await run(tiers.saveTheme({ ...ownTheme("own-a", pairOne, 1), title: "Lunch", version: 2 }));
    const kept = await run(tiers.themesOf(pairOne));
    expect(kept.map(({ id, title, version }) => [id, title, version])).toEqual([
      ["own-b", "Brunch", 1],
      ["own-a", "Lunch", 2],
    ]);
    expect(kept[1]?.cards).toEqual(ownTheme("own-a", pairOne, 1).cards);

    await run(tiers.removeTheme(pairTwo, "own-a"));
    expect(await run(tiers.themesOf(pairOne))).toHaveLength(2);
    await run(tiers.removeTheme(pairOne, "own-a"));
    expect((await run(tiers.themesOf(pairOne))).map(({ id }) => id)).toEqual(["own-b"]);

    await run(tiers.forgetPairs([pairOne]));
    expect(await run(tiers.themesOf(pairOne))).toEqual([]);
    expect(await run(tiers.themesOf(pairTwo))).toHaveLength(1);
  });
});
