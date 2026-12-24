import { Effect, Exit, Layer, Ref, Schema } from "effect";
import { describe, expect, it } from "vitest";
import { PartnerPush, type PartnerAlert } from "@billet/backend-modules/partner-push";
import { UserId } from "@billet/contracts-domain/ids";
import { PairId } from "@billet/contracts-domain/pair-id";
import type { Ranking, TierCard } from "@billet/contracts-tiers/tier-card";
import { themeOf } from "@billet/contracts-tiers/tier-themes";
import type { TiersPlus } from "@billet/contracts-tiers/tiers-api";
import { TiersAccess, type TiersPair } from "../src/tiers-access.ts";
import { TierGameIds } from "../src/tiers-ids.ts";
import { TiersService } from "../src/tiers-service.ts";
import { inMemoryTiersRepository, type TiersTables } from "./in-memory-tiers-repository.ts";

const user = Schema.decodeSync(UserId);
const leo = user("leo");
const mia = user("mia");
const solo = user("solo");
const pairId = Schema.decodeSync(PairId)("pair-1");

const paired: ReadonlyMap<UserId, TiersPair> = new Map([
  [leo, { pairId, partnerId: mia }],
  [mia, { pairId, partnerId: leo }],
]);

const dinners = themeOf("dinners")!;
const cardIds = dinners.cards.map(({ id }) => id);
const allIn = (row: "s" | "a" | "b" | "c" | "d"): Ranking =>
  Object.fromEntries(cardIds.map((card) => [card, row]));
const leoList: Ranking = { ...allIn("b"), pizza: "s", salad: "d" };
const miaList: Ranking = { ...allIn("b"), pizza: "s", salad: "a" };

interface World {
  readonly tables: Ref.Ref<TiersTables>;
  readonly sent: Ref.Ref<ReadonlyArray<{ to: UserId; alert: PartnerAlert }>>;
  /** Ids already given, so games started across calls never share one. */
  readonly ids: Ref.Ref<number>;
}

const makeWorld = (): Promise<World> =>
  Effect.runPromise(
    Effect.all({
      tables: Ref.make<TiersTables>({ games: [], lists: [], themes: [] }),
      sent: Ref.make<ReadonlyArray<{ to: UserId; alert: PartnerAlert }>>([]),
      ids: Ref.make(0),
    }),
  );

/** Runs `use` as `who`, with Plus as given, against the world's tables. */
const as = <A, E>(
  world: World,
  who: UserId,
  use: (
    service: TiersService["Service"],
    caller: Effect.Success<ReturnType<TiersService["Service"]["caller"]>>,
  ) => Effect.Effect<A, E>,
  options: {
    readonly plus?: TiersPlus;
    readonly open?: boolean;
    readonly media?: ReadonlyArray<string>;
  } = {},
) =>
  Effect.runPromiseExit(
    TiersService.use((service) =>
      Effect.flatMap(service.caller(who, "2.0.0"), (caller) => use(service, caller)),
    ).pipe(
      Effect.provide(
        TiersService.layer.pipe(
          Layer.provide(
            Layer.mergeAll(
              inMemoryTiersRepository(world.tables),
              TiersAccess.fixed({
                pairs: paired,
                open: options.open ?? true,
                plus: options.plus ?? "offered",
                ...(options.media === undefined ? {} : { media: options.media }),
              }),
              Layer.succeed(TierGameIds, {
                next: Ref.updateAndGet(world.ids, (n) => n + 1).pipe(
                  Effect.map((n) => `game-${n}`),
                ),
              }),
              PartnerPush.recording(world.sent),
            ),
          ),
        ),
      ),
    ),
  );

const value = <A, E>(exit: Exit.Exit<A, E>): A => {
  if (Exit.isSuccess(exit)) return exit.value;
  throw new Error(`expected success, got ${JSON.stringify(exit.cause)}`);
};

const failureTag = <A, E>(exit: Exit.Exit<A, E>): string | undefined =>
  Exit.isFailure(exit)
    ? (Exit.findErrorOption(exit).pipe((found) =>
        found._tag === "Some" ? (found.value as { _tag: string })._tag : undefined,
      ) as string | undefined)
    : undefined;

describe("tier lists", () => {
  it("is closed while the flag is off for the caller", async () => {
    const world = await makeWorld();
    const exit = await as(world, leo, (tiers, who) => tiers.home(who), { open: false });
    expect(failureTag(exit)).toBe("TiersNotFound");
  });

  it("offers an unpaired caller nothing to start", async () => {
    const world = await makeWorld();
    const home = value(await as(world, solo, (tiers, who) => tiers.home(who)));
    expect(home).toMatchObject({ paired: false, newGame: "unpaired", current: null });
    const start = await as(world, solo, (tiers, who) => tiers.start(who, { theme: "dinners" }));
    expect(failureTag(start)).toBe("TiersConflict");
  });

  it("plays one free game: rank, guess, open side by side, and tell the partner each turn", async () => {
    const world = await makeWorld();
    const before = value(await as(world, leo, (tiers, who) => tiers.home(who)));
    expect(before.newGame).toBe("free");

    const started = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" })),
    );
    expect(started).toMatchObject({ startedBy: "me", state: "ranking", free: true, mine: null });
    expect(started.guessCards).toHaveLength(3);

    const [guessCard] = started.guessCards;
    const leoGuess = [{ card: guessCard!, row: miaList[guessCard!]! }];
    const leoDone = value(
      await as(world, leo, (tiers, who) =>
        tiers.saveList(who, { game: started.id, ranking: leoList, guesses: leoGuess }),
      ),
    );
    expect(leoDone).toMatchObject({ partner: "none", result: null });

    const miaSees = value(await as(world, mia, (tiers, who) => tiers.home(who)));
    expect(miaSees.current).toMatchObject({ startedBy: "partner", partner: "ranked", mine: null });

    const opened = value(
      await as(world, mia, (tiers, who) =>
        tiers.saveList(who, { game: started.id, ranking: miaList, guesses: [] }),
      ),
    );
    expect(opened.state).toBe("open");
    expect(opened.result?.partner).toEqual(leoList);
    expect(opened.result?.sameRow).toHaveLength(11);
    expect(opened.result?.furthest).toEqual(["salad"]);
    expect(opened.result?.myGuesses).toEqual([]);
    expect(opened.result?.partnerGuesses).toEqual([
      { card: guessCard, guessed: miaList[guessCard!], actual: miaList[guessCard!], right: true },
    ]);

    const sent = await Effect.runPromise(Ref.get(world.sent));
    expect(sent.map(({ to, alert }) => [to, alert.body])).toEqual([
      [mia, "Your partner started a tier list: Dinners. Your turn, whenever you like."],
      [leo, "Both lists are in: Dinners. See them side by side."],
    ]);
    expect(sent.every(({ alert }) => alert.thread === "tier-lists")).toBe(true);

    const after = value(await as(world, leo, (tiers, who) => tiers.home(who)));
    expect(after).toMatchObject({ newGame: "locked", current: null });
    const second = await as(world, mia, (tiers, who) => tiers.start(who, { theme: "chores" }));
    expect(failureTag(second)).toBe("TiersNeedsPlus");
    expect(after.past).toEqual([
      expect.objectContaining({ id: started.id, title: "Dinners", sameRow: 11, cards: 12 }),
    ]);
    // The free game's result, the partner's list included, stays without Plus.
    const kept = value(await as(world, leo, (tiers, who) => tiers.game(who, started.id)));
    expect(kept.result?.partner).toEqual(miaList);
  });

  it("needs Plus for a second game, and for a Plus theme even as the free game", async () => {
    const world = await makeWorld();
    const plusTheme = await as(world, leo, (tiers, who) =>
      tiers.start(who, { theme: "evening-kinds" }),
    );
    expect(failureTag(plusTheme)).toBe("TiersNeedsPlus");

    const first = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "chores" })),
    );
    await as(world, leo, (tiers, who) =>
      tiers.saveList(who, { game: first.id, ranking: leoList, guesses: [] }),
    );
    // A different theme's cards don't fit the game.
    const wrong = await as(world, mia, (tiers, who) =>
      tiers.saveList(who, { game: first.id, ranking: leoList, guesses: [] }),
    );
    expect(failureTag(wrong)).toBe("TiersInvalid");
  });

  it("lets either partner's Plus start any theme, and the game is played by both", async () => {
    const world = await makeWorld();
    const plus = { plus: "active" as const };
    const game = value(
      await as(world, mia, (tiers, who) => tiers.start(who, { theme: "evening-kinds" }), plus),
    );
    expect(game.free).toBe(false);
    const busy = await as(world, leo, (tiers, who) => tiers.start(who, { theme: "gifts" }), plus);
    expect(failureTag(busy)).toBe("TiersConflict");
    const home = value(await as(world, leo, (tiers, who) => tiers.home(who), plus));
    expect(home.newGame).toBe("busy");
    // After Plus, the free game is still there to play.
    const free = value(await as(world, leo, (tiers, who) => tiers.home(who)));
    expect(free.current?.id).toBe(game.id);
  });

  it("locks both lists once open, and lets only the starter drop a game not yet open", async () => {
    const world = await makeWorld();
    const game = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" })),
    );
    const notYours = await as(world, mia, (tiers, who) => tiers.drop(who, game.id));
    expect(failureTag(notYours)).toBe("TiersConflict");
    const dropped = value(await as(world, leo, (tiers, who) => tiers.drop(who, game.id)));
    expect(dropped).toMatchObject({ current: null, newGame: "free" });

    const again = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" })),
    );
    await as(world, leo, (tiers, who) =>
      tiers.saveList(who, { game: again.id, ranking: leoList, guesses: [] }),
    );
    await as(world, mia, (tiers, who) =>
      tiers.saveList(who, { game: again.id, ranking: miaList, guesses: [] }),
    );
    const late = await as(world, leo, (tiers, who) =>
      tiers.saveList(who, { game: again.id, ranking: miaList, guesses: [] }),
    );
    expect(failureTag(late)).toBe("TiersConflict");
    expect(failureTag(await as(world, leo, (tiers, who) => tiers.drop(who, again.id)))).toBe(
      "TiersConflict",
    );
  });

  it("refuses guesses off the game's guess cards", async () => {
    const world = await makeWorld();
    const game = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" })),
    );
    const off = cardIds.find((card) => !game.guessCards.includes(card))!;
    const exit = await as(world, leo, (tiers, who) =>
      tiers.saveList(who, { game: game.id, ranking: leoList, guesses: [{ card: off, row: "s" }] }),
    );
    expect(failureTag(exit)).toBe("TiersInvalid");
  });

  it("forgets every game of a pair that ended", async () => {
    const world = await makeWorld();
    await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" }));
    await as(world, leo, (tiers) => tiers.forgetPairs([pairId]));
    const tables = await Effect.runPromise(Ref.get(world.tables));
    expect(tables).toEqual({ games: [], lists: [], themes: [] });
  });

  it("serves the card library to anyone it is open to", async () => {
    const world = await makeWorld();
    const library = value(await as(world, leo, (tiers) => Effect.succeed(tiers.library)));
    expect(library.categories.length).toBe(6);
  });
});

const ownCards = (count: number): ReadonlyArray<TierCard> =>
  Array.from({ length: count }, (_, index) => ({
    id: `card-${index}`,
    word: `Card ${index}`,
    picture: { kind: "emoji", emoji: "🍕" },
  }));

const ownTheme = (cards: ReadonlyArray<TierCard> = ownCards(5)) => ({
  id: null,
  title: "Weekend breakfasts",
  emoji: "🥞",
  cards,
  from: "library" as const,
});

const photoKey = "pairs/pair-1/notes/a.jpg";

const photoCard: TierCard = {
  id: "photo",
  word: "Our cafe",
  picture: { kind: "image", image: photoKey, source: "pair", attribution: null },
};

describe("own themes", () => {
  it("need Plus and a partner", async () => {
    const world = await makeWorld();
    const offered = await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme()));
    expect(failureTag(offered)).toBe("TiersNeedsPlus");
    const solo_ = await as(world, solo, (tiers, who) => tiers.saveTheme(who, ownTheme()), {
      plus: "active",
    });
    expect(failureTag(solo_)).toBe("TiersConflict");
  });

  it("are kept for the pair, seen by both, changed with a new version and deleted", async () => {
    const world = await makeWorld();
    const made = value(
      await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme()), { plus: "active" }),
    );
    const [theme] = made.own ?? [];
    expect(theme).toMatchObject({ id: "own-game-1", madeBy: "me", version: 1 });

    const seen = value(await as(world, mia, (tiers, who) => tiers.home(who)));
    expect(seen.own?.map(({ madeBy }) => madeBy)).toEqual(["partner"]);

    const changed = value(
      await as(
        world,
        mia,
        (tiers, who) =>
          tiers.saveTheme(who, { ...ownTheme(ownCards(6)), id: theme!.id, title: "Brunch" }),
        { plus: "active" },
      ),
    );
    expect(changed.own).toMatchObject([
      { id: theme!.id, title: "Brunch", madeBy: "partner", version: 2 },
    ]);

    const gone = value(
      await as(world, mia, (tiers, who) => tiers.deleteTheme(who, { theme: theme!.id })),
    );
    expect(gone.own).toEqual([]);
  });

  it("refuse a repeated card, another pair's photo and an unknown theme", async () => {
    const world = await makeWorld();
    const repeated = [...ownCards(4), ownCards(1)[0]!];
    const twice = await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme(repeated)), {
      plus: "active",
    });
    expect(failureTag(twice)).toBe("TiersInvalid");

    const withPhoto = ownTheme([...ownCards(4), photoCard]);
    const notOurs = await as(world, leo, (tiers, who) => tiers.saveTheme(who, withPhoto), {
      plus: "active",
    });
    expect(failureTag(notOurs)).toBe("TiersInvalid");
    const ours = await as(world, leo, (tiers, who) => tiers.saveTheme(who, withPhoto), {
      plus: "active",
      media: [photoKey],
    });
    expect(Exit.isSuccess(ours)).toBe(true);

    const unknown = await as(
      world,
      leo,
      (tiers, who) => tiers.saveTheme(who, { ...ownTheme(), id: "own-nope" }),
      { plus: "active" },
    );
    expect(failureTag(unknown)).toBe("TiersNotFound");
  });

  it("start a game under Plus only, which keeps its cards when the theme changes", async () => {
    const world = await makeWorld();
    const made = value(
      await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme()), { plus: "active" }),
    );
    const id = made.own![0]!.id;
    const free = await as(world, leo, (tiers, who) => tiers.start(who, { theme: id }));
    expect(failureTag(free)).toBe("TiersNeedsPlus");

    const game = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: id }), { plus: "active" }),
    );
    expect(game.theme).toMatchObject({ ref: id, title: "Weekend breakfasts" });
    expect(game.free).toBe(false);

    await as(world, leo, (tiers, who) => tiers.deleteTheme(who, { theme: id }));
    const after = value(await as(world, mia, (tiers, who) => tiers.game(who, game.id)));
    expect(after.theme.cards).toHaveLength(5);
  });

  it("go with the pair", async () => {
    const world = await makeWorld();
    await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme()), { plus: "active" });
    await as(world, leo, (tiers) => tiers.forgetPairs([pairId]));
    const tables = await Effect.runPromise(Ref.get(world.tables));
    expect(tables.themes).toEqual([]);
  });
});

describe("while Plus is closed", () => {
  const closed = { plus: "closed" as const };

  const playBoth = async (world: World, theme: string) => {
    const game = value(await as(world, leo, (tiers, who) => tiers.start(who, { theme }), closed));
    const cards = themeOf(theme)!.cards.map(({ id }) => id);
    const ranking: Ranking = Object.fromEntries(cards.map((card) => [card, "b"]));
    for (const who of [leo, mia]) {
      await as(
        world,
        who,
        (tiers, caller) => tiers.saveList(caller, { game: game.id, ranking, guesses: [] }),
        closed,
      );
    }
    return game;
  };

  it("keeps new games on starter themes open after the free one", async () => {
    const world = await makeWorld();
    const first = await playBoth(world, "dinners");
    expect(first.free).toBe(true);

    const home = value(await as(world, leo, (tiers, who) => tiers.home(who), closed));
    expect(home).toMatchObject({ plus: "closed", newGame: "free", current: null });

    const second = await playBoth(world, "chores");
    expect(second.free).toBe(true);
    const after = value(await as(world, mia, (tiers, who) => tiers.home(who), closed));
    expect(after.past).toHaveLength(2);
  });

  it("still starts no Plus theme, own theme or list together", async () => {
    const world = await makeWorld();
    const plusTheme = await as(
      world,
      leo,
      (tiers, who) => tiers.start(who, { theme: "evening-kinds" }),
      closed,
    );
    expect(failureTag(plusTheme)).toBe("TiersNeedsPlus");
    const own = await as(world, leo, (tiers, who) => tiers.saveTheme(who, ownTheme()), closed);
    expect(failureTag(own)).toBe("TiersNeedsPlus");
    const game = await playBoth(world, "dinners");
    const together = await as(
      world,
      leo,
      (tiers, who) => tiers.saveTogether(who, { game: game.id, ranking: leoList, version: 0 }),
      closed,
    );
    expect(failureTag(together)).toBe("TiersNeedsPlus");
  });

  it("locks new games again once Plus is offered", async () => {
    const world = await makeWorld();
    await playBoth(world, "dinners");
    await playBoth(world, "chores");
    const offered = value(await as(world, leo, (tiers, who) => tiers.home(who)));
    expect(offered.newGame).toBe("locked");
  });
});

describe("one list together", () => {
  const openGame = async (world: World) => {
    const game = value(
      await as(world, leo, (tiers, who) => tiers.start(who, { theme: "dinners" })),
    );
    await as(world, leo, (tiers, who) =>
      tiers.saveList(who, { game: game.id, ranking: leoList, guesses: [] }),
    );
    return game;
  };

  it("waits for both lists, and needs Plus", async () => {
    const world = await makeWorld();
    const game = await openGame(world);
    const early = await as(
      world,
      leo,
      (tiers, who) => tiers.saveTogether(who, { game: game.id, ranking: leoList, version: 0 }),
      { plus: "active" },
    );
    expect(failureTag(early)).toBe("TiersConflict");

    await as(world, mia, (tiers, who) =>
      tiers.saveList(who, { game: game.id, ranking: miaList, guesses: [] }),
    );
    const offered = await as(world, leo, (tiers, who) =>
      tiers.saveTogether(who, { game: game.id, ranking: leoList, version: 0 }),
    );
    expect(failureTag(offered)).toBe("TiersNeedsPlus");
  });

  it("is saved by either partner, and refuses a save from an older version", async () => {
    const world = await makeWorld();
    const game = await openGame(world);
    await as(world, mia, (tiers, who) =>
      tiers.saveList(who, { game: game.id, ranking: miaList, guesses: [] }),
    );
    const first = value(
      await as(
        world,
        leo,
        (tiers, who) => tiers.saveTogether(who, { game: game.id, ranking: leoList, version: 0 }),
        { plus: "active" },
      ),
    );
    expect(first.together).toMatchObject({ version: 1, movedBy: "me" });

    const seen = value(await as(world, mia, (tiers, who) => tiers.game(who, game.id)));
    expect(seen.together).toMatchObject({ version: 1, movedBy: "partner", ranking: leoList });

    const stale = await as(
      world,
      mia,
      (tiers, who) => tiers.saveTogether(who, { game: game.id, ranking: miaList, version: 0 }),
      { plus: "active" },
    );
    expect(failureTag(stale)).toBe("TiersConflict");

    const second = value(
      await as(
        world,
        mia,
        (tiers, who) => tiers.saveTogether(who, { game: game.id, ranking: miaList, version: 1 }),
        { plus: "active" },
      ),
    );
    expect(second.together).toMatchObject({ version: 2, movedBy: "me", ranking: miaList });
  });

  it("refuses a list that doesn't fit the game", async () => {
    const world = await makeWorld();
    const game = await openGame(world);
    await as(world, mia, (tiers, who) =>
      tiers.saveList(who, { game: game.id, ranking: miaList, guesses: [] }),
    );
    const exit = await as(
      world,
      leo,
      (tiers, who) =>
        tiers.saveTogether(who, { game: game.id, ranking: { pizza: "s" }, version: 0 }),
      { plus: "active" },
    );
    expect(failureTag(exit)).toBe("TiersInvalid");
  });
});
