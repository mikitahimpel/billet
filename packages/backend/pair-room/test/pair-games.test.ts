import { Effect, Layer, Schema } from "effect";
import { TestClock } from "effect/testing";
import { describe, expect, it } from "vitest";
import type { UserId } from "@billet/contracts-domain/ids";
import {
  type PairGameKind,
  PairGameMoveId,
  type PairGameMoveKind,
  PairGameRoundId,
} from "@billet/contracts-domain/pair-game";
import type { PairGameMoveRequest } from "@billet/contracts-http-api/pair-games";
import { RoomStore } from "../src/room-store.ts";
import {
  decidePairGame,
  type PairGameRow,
  PairGamesRoom,
  PairGamesStore,
  pairGameMovesPerRound,
  pairGameRoundView,
  pairGamesView,
} from "../src/pair-games.ts";
import type { PlayPass } from "../src/play.ts";
import { memoryPlayFree } from "./memory-play-store.ts";
import { active, alice, bob, mallory, vacant } from "./samples.ts";

const roundId = Schema.decodeUnknownSync(PairGameRoundId);
const moveId = Schema.decodeUnknownSync(PairGameMoveId);
const first = roundId("s-e-3f2a9c01d4b7e6a0");
const second = roundId("s-m-0b1c2d3e4f5a6b7c");

const request = (
  kind: PairGameMoveKind,
  id: string,
  round = first,
  args: ReadonlyArray<number> = [],
  game: PairGameKind = "sudoku",
): PairGameMoveRequest => ({ game, round, id: moveId(id), kind, args });

/** Stores what `decidePairGame` writes, as the store does. */
const apply = (
  rows: ReadonlyArray<PairGameRow>,
  by: UserId,
  move: PairGameMoveRequest,
  at = 1,
): ReadonlyArray<PairGameRow> => {
  const inGame = rows.filter((row) => row.game === move.game);
  const decision = decidePairGame(inGame, by, move, at);
  switch (decision._tag) {
    case "Start":
      return [...rows.filter((row) => row.game !== move.game), decision.write];
    case "Append":
      return [...rows, decision.write];
    case "Keep":
    case "Full":
      return rows;
  }
};

const started = apply([], alice, request("start", "m-1"));

describe("decidePairGame", () => {
  it("starts a round as move 1 when the game has none", () => {
    expect(decidePairGame([], alice, request("start", "m-1"), 5)).toEqual({
      _tag: "Start",
      write: {
        game: "sudoku",
        round: first,
        n: 1,
        id: "m-1",
        member: alice,
        kind: "start",
        args: [],
        at: 5,
      },
    });
  });

  it("keeps a retry of a move the same member stored, whatever it says now", () => {
    const rows = apply(started, bob, request("set", "m-2", first, [4, 7]));
    expect(decidePairGame(rows, bob, request("set", "m-2", first, [4, 8]), 9)).toEqual({
      _tag: "Keep",
    });
    expect(decidePairGame(rows, alice, request("start", "m-1"), 9)).toEqual({ _tag: "Keep" });
  });

  it("lets the partner use an id the other member used", () => {
    const decision = decidePairGame(started, bob, request("set", "m-1", first, [0, 1]), 2);
    expect(decision).toMatchObject({ _tag: "Append", write: { n: 2, member: bob } });
  });

  it("keeps a start of the current round, from either member", () => {
    expect(decidePairGame(started, bob, request("start", "b-1"), 2)).toEqual({ _tag: "Keep" });
  });

  it("starts a new round as move 1, and the store drops the old one", () => {
    let rows = apply(started, bob, request("set", "m-2", first, [4, 7]));
    expect(decidePairGame(rows, bob, request("start", "m-3", second), 3)).toMatchObject({
      _tag: "Start",
      write: { round: second, n: 1 },
    });
    rows = apply(rows, bob, request("start", "m-3", second), 3);
    expect(pairGameRoundView(rows, "sudoku", first)).toMatchObject({
      round: second,
      moves: [{ id: "m-3", n: 1, by: bob }],
    });
    expect(rows).toHaveLength(1);
  });

  it("numbers moves of the current round one after the last", () => {
    let rows = apply(started, bob, request("set", "m-2", first, [4, 7]), 2);
    rows = apply(rows, alice, request("mark", "m-3", first, [4, 2]), 3);
    rows = apply(rows, bob, request("clear", "m-4", first, [4]), 4);
    expect(
      pairGameRoundView(rows, "sudoku", first).moves.map((move) => [move.n, move.kind]),
    ).toEqual([
      [1, "start"],
      [2, "set"],
      [3, "mark"],
      [4, "clear"],
    ]);
  });

  it("keeps a move for a round that is not current, stale or never started", () => {
    const rows = apply(started, bob, request("start", "m-2", second));
    expect(decidePairGame(rows, alice, request("set", "m-3", first, [0, 1]), 3)).toEqual({
      _tag: "Keep",
    });
    expect(decidePairGame([], alice, request("set", "m-3", first, [0, 1]), 3)).toEqual({
      _tag: "Keep",
    });
  });

  it("refuses the move past the limit of a round, still keeps its retries, and lets a new round start", () => {
    const full: ReadonlyArray<PairGameRow> = Array.from(
      { length: pairGameMovesPerRound },
      (_, index) => ({
        game: "sudoku",
        round: first,
        n: index + 1,
        id: moveId(`m-${index}`),
        member: alice,
        kind: index === 0 ? "start" : "set",
        args: [index % 81, 1],
        at: index,
      }),
    );
    expect(decidePairGame(full, bob, request("set", "one-more", first, [0, 2]), 1)).toEqual({
      _tag: "Full",
    });
    expect(decidePairGame(full, alice, request("set", "m-7", first, [7, 1]), 1)).toEqual({
      _tag: "Keep",
    });
    expect(decidePairGame(full, bob, request("start", "fresh", second), 1)._tag).toBe("Start");
  });
});

describe("pair games views", () => {
  it("answers an empty view of the asked round when the game has none", () => {
    expect(pairGameRoundView([], "shelf", first)).toEqual({
      game: "shelf",
      round: first,
      moves: [],
    });
  });

  it("lists the current round of each game that has one, sudoku first", () => {
    expect(pairGamesView([])).toEqual({ rounds: [] });
    let rows = apply([], bob, request("start", "w-1", second, [], "shelf"));
    rows = apply(rows, alice, request("start", "s-1"));
    expect(pairGamesView(rows).rounds.map((round) => [round.game, round.round])).toEqual([
      ["sudoku", first],
      ["shelf", second],
    ]);
  });

  it("keeps a Two keys round beside the puzzles' without touching them", () => {
    const lock = roundId("k-g-00000000000000ab");
    let rows = apply([], alice, request("start", "s-1"));
    rows = apply(rows, bob, request("start", "k-1", lock, [], "keys"));
    rows = apply(rows, alice, request("set", "k-2", lock, [0, 3], "keys"));
    expect(pairGamesView(rows).rounds.map((round) => [round.game, round.moves.length])).toEqual([
      ["sudoku", 1],
      ["keys", 2],
    ]);
  });
});

describe("PairGamesRoom", () => {
  const roomWith = (state: typeof active | typeof vacant) => {
    let rows: ReadonlyArray<PairGameRow> = [];
    const store = Layer.succeed(PairGamesStore, {
      all: Effect.sync(() => rows),
      start: (row) =>
        Effect.sync(() => void (rows = [...rows.filter((kept) => kept.game !== row.game), row])),
      append: (row) => Effect.sync(() => void (rows = [...rows, row])),
      forget: Effect.sync(() => void (rows = [])),
    });
    const room = Layer.succeed(RoomStore, {
      load: Effect.succeed(state),
    } as unknown as RoomStore["Service"]);
    const free = memoryPlayFree();
    const layers = Layer.mergeAll(store, room, free.layer);
    return Object.assign(Effect.runSync(PairGamesRoom.make.pipe(Effect.provide(layers))), {
      free: free.rows,
    });
  };
  const at = <A>(millis: number, effect: Effect.Effect<A>) =>
    Effect.runPromise(
      TestClock.setTime(millis).pipe(Effect.andThen(effect), Effect.provide(TestClock.layer())),
    );
  const move = (kind: PairGameMoveKind, id: string, args: ReadonlyArray<number> = []) =>
    ({ _tag: "Move", ...request(kind, id, first, args) }) as const;

  describe("the free game of a Plus game", () => {
    const start = (id: string, round: PairGameRoundId, pass: PlayPass, game: PairGameKind) =>
      ({ _tag: "Move", ...request("start", id, round, [], game), pass }) as const;

    it("lets the first round go metered, refuses a second, and always lets the first go on", async () => {
      const games = roomWith(active);
      const begun = await at(1, games.run(alice, start("m-1", first, "metered", "sudoku")));
      expect(begun.result._tag).toBe("Done");
      expect(games.free()).toEqual([{ game: "sudoku", ref: first, at: 1 }]);
      const next = await at(2, games.run(bob, start("m-2", second, "metered", "sudoku")));
      expect(next).toEqual({ result: { _tag: "Refused", reason: "NeedsPlus" } });
      const set = await at(
        3,
        games.run(bob, { _tag: "Move", ...request("set", "m-3", first, [4, 7]) }),
      );
      expect(set.result).toMatchObject({ _tag: "Done", round: { round: first } });
      const retry = await at(4, games.run(alice, start("m-1", first, "metered", "sudoku")));
      expect(retry.result._tag).toBe("Done");
    });

    it("starts under Plus without using the free game, and counts each game on its own", async () => {
      const games = roomWith(active);
      await at(1, games.run(alice, start("m-1", first, "plus", "sudoku")));
      expect(games.free()).toEqual([]);
      const shelf = roundId("w-00000000000000ab");
      await at(2, games.run(alice, start("w-1", shelf, "metered", "shelf")));
      const sudoku = await at(3, games.run(alice, start("m-2", second, "metered", "sudoku")));
      expect(sudoku.result._tag).toBe("Done");
      expect(games.free().map((row) => row.game)).toEqual(["shelf", "sudoku"]);
    });

    it("lets every round go open, and never meters the kitchen", async () => {
      const games = roomWith(active);
      await at(1, games.run(alice, start("m-1", first, "open", "sudoku")));
      const again = await at(2, games.run(alice, start("m-2", second, "open", "sudoku")));
      expect(again.result._tag).toBe("Done");
      const table = roundId("table-1");
      const kitchen = await at(3, games.run(alice, start("k-1", table, "metered", "kitchen")));
      expect(kitchen.result._tag).toBe("Done");
      expect(games.free().map((row) => row.game)).toEqual(["sudoku"]);
    });
  });

  it("stamps the room's clock, names the stored move, and names none for a retry", async () => {
    const games = roomWith(active);
    await at(1_000, games.run(alice, move("start", "m-1")));
    const set = await at(2_000, games.run(bob, move("set", "m-2", [4, 7])));
    expect(set).toEqual({
      result: {
        _tag: "Done",
        round: {
          game: "sudoku",
          round: first,
          moves: [
            { id: "m-1", n: 1, by: alice, kind: "start", args: [], at: 1_000 },
            { id: "m-2", n: 2, by: bob, kind: "set", args: [4, 7], at: 2_000 },
          ],
        },
      },
      moved: {
        game: "sudoku",
        round: first,
        move: { id: "m-2", n: 2, by: bob, kind: "set", args: [4, 7], at: 2_000 },
      },
    });
    const retry = await at(3_000, games.run(bob, move("set", "m-2", [4, 7])));
    expect(retry).toEqual({ result: set.result });
    const listed = await at(3_000, games.run(alice, { _tag: "View" }));
    expect(listed.result).toMatchObject({
      _tag: "Listed",
      view: { rounds: [{ game: "sudoku", round: first, moves: [{ n: 1 }, { n: 2 }] }] },
    });
  });

  it("names the turn a move hands over, on a retry too, and never stores the word", async () => {
    const games = roomWith(active);
    const board = roundId("c-00000000000000ab");
    const step = (id: string, args: ReadonlyArray<number>, handsOver?: boolean) =>
      ({
        _tag: "Move",
        ...request(args.length === 0 ? "start" : "place", id, board, args, "checkers"),
        ...(handsOver === undefined ? {} : { handsOver }),
      }) as const;
    const start = await at(1, games.run(alice, step("c-1", [], false)));
    expect(start.turn).toBeUndefined();
    const jump = await at(2, games.run(alice, step("c-2", [40, 33])));
    expect(jump.turn).toBeUndefined();
    const ends = await at(3, games.run(alice, step("c-3", [33, 26], true)));
    expect(ends.turn).toEqual({ game: "checkers", round: board, n: 3 });
    expect(ends.moved?.move).not.toHaveProperty("handsOver");
    const retry = await at(4, games.run(alice, step("c-3", [33, 26], true)));
    expect(retry).toEqual({ result: ends.result, turn: ends.turn });
    expect(Effect.runSync(games.turnRecipient({ game: "checkers", round: board, n: 3 }))).toBe(bob);
    // Alice's own later step leaves the turn Bob's; Bob's answer ends it.
    await at(5, games.run(alice, step("c-4", [26, 19])));
    expect(Effect.runSync(games.turnRecipient({ game: "checkers", round: board, n: 3 }))).toBe(bob);
    await at(6, games.run(bob, step("c-5", [17, 24], true)));
    expect(
      Effect.runSync(games.turnRecipient({ game: "checkers", round: board, n: 3 })),
    ).toBeUndefined();
    expect(Effect.runSync(games.turnRecipient({ game: "checkers", round: board, n: 5 }))).toBe(
      alice,
    );
    expect(
      Effect.runSync(games.turnRecipient({ game: "checkers", round: first, n: 5 })),
    ).toBeUndefined();
  });

  it("refuses strangers and a vacant room, and forgets every move", async () => {
    const games = roomWith(active);
    await at(1, games.run(alice, move("start", "m-1")));
    expect((await at(2, games.run(mallory, { _tag: "View" }))).result).toEqual({
      _tag: "Refused",
      reason: "NotOpen",
    });
    expect((await at(2, roomWith(vacant).run(alice, move("start", "m-1")))).result).toEqual({
      _tag: "Refused",
      reason: "NotOpen",
    });
    await at(3, games.forget);
    expect((await at(4, games.run(alice, { _tag: "View" }))).result).toEqual({
      _tag: "Listed",
      view: { rounds: [] },
    });
  });
});
