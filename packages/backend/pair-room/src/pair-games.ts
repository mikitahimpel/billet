import { Clock, Context, Effect, Layer, Schema, Semaphore } from "effect";
import { EpochMillis, UserId } from "@billet/contracts-domain/ids";
import {
  PairGameArgs,
  PairGameKind,
  PairGameMove,
  PairGameMoveId,
  PairGameMoveKind,
  PairGameRound,
  PairGameRoundId,
} from "@billet/contracts-domain/pair-game";
import { PairGameMoveRequest, PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import { RoomStore } from "./room-store.ts";

/** Moves one round holds; a puzzle solved by hand takes a few hundred. */
export const pairGameMovesPerRound = 4000;

/** One move as the room stores it. The store keeps only each game's current round. */
export const PairGameRow = Schema.Struct({
  game: PairGameKind,
  round: PairGameRoundId,
  n: Schema.Int,
  id: PairGameMoveId,
  member: UserId,
  kind: PairGameMoveKind,
  args: PairGameArgs,
  at: EpochMillis,
});
export type PairGameRow = typeof PairGameRow.Type;

const moveOf = ({ id, n, member, kind, args, at }: PairGameRow): PairGameMove => ({
  id,
  n,
  by: member,
  kind,
  args,
  at,
});

/**
 * What a move does: nothing, a new current round that replaces the game's older ones, one more
 * move in the current round, or that the round holds too many.
 */
export type PairGameDecision =
  | { readonly _tag: "Keep" }
  | { readonly _tag: "Start"; readonly write: PairGameRow }
  | { readonly _tag: "Append"; readonly write: PairGameRow }
  | { readonly _tag: "Full" };

const byN = (a: PairGameRow, b: PairGameRow) => a.n - b.n;

/** A start deletes the game's other rounds, so the rows of one game hold one round at most. */
const currentRoundOf = (rows: ReadonlyArray<PairGameRow>): PairGameRoundId | undefined =>
  rows[0]?.round;

/**
 * Pure. `rows` are the rows of `request.game`. The server knows no rules of the games: it orders
 * the moves of the current round and drops what a retry or a stale phone sends again.
 */
export const decidePairGame = (
  rows: ReadonlyArray<PairGameRow>,
  by: UserId,
  request: PairGameMoveRequest,
  at: EpochMillis,
): PairGameDecision => {
  if (rows.some((row) => row.member === by && row.id === request.id)) return { _tag: "Keep" };
  const current = currentRoundOf(rows);
  const row = { ...request, member: by, at };
  if (request.kind === "start") {
    return request.round === current
      ? { _tag: "Keep" }
      : { _tag: "Start", write: { ...row, n: 1 } };
  }
  if (request.round !== current) return { _tag: "Keep" };
  if (rows.length >= pairGameMovesPerRound) return { _tag: "Full" };
  const last = rows.reduce((highest, kept) => Math.max(highest, kept.n), 0);
  return { _tag: "Append", write: { ...row, n: last + 1 } };
};

/** The game's current round, or `round` with no moves when the game has none. */
export const pairGameRoundView = (
  rows: ReadonlyArray<PairGameRow>,
  game: PairGameKind,
  round: PairGameRoundId,
): PairGameRound => {
  const inGame = rows.filter((row) => row.game === game);
  const current = currentRoundOf(inGame);
  if (current === undefined) return { game, round, moves: [] };
  const moves = inGame.toSorted(byN).map(moveOf);
  return { game, round: current, moves };
};

/** The current round of each game that has one, in the order of `PairGameKind`. */
export const pairGamesView = (rows: ReadonlyArray<PairGameRow>): PairGamesResponse => ({
  rounds: PairGameKind.literals.flatMap((game) => {
    const current = currentRoundOf(rows.filter((row) => row.game === game));
    return current === undefined ? [] : [pairGameRoundView(rows, game, current)];
  }),
});

/** The moves of one room. Failures are defects, as for `RoomStore`. */
export class PairGamesStore extends Context.Service<
  PairGamesStore,
  {
    readonly all: Effect.Effect<ReadonlyArray<PairGameRow>>;
    /** Deletes every row of `row.game`, then stores `row`. */
    readonly start: (row: PairGameRow) => Effect.Effect<void>;
    readonly append: (row: PairGameRow) => Effect.Effect<void>;
    /** Deletes every move: the pair is ending. */
    readonly forget: Effect.Effect<void>;
  }
>()("@billet/backend-pair-room/PairGamesStore") {}

export const PairGamesCommand = Schema.TaggedUnion({
  View: {},
  Move: PairGameMoveRequest.fields,
});
export type PairGamesCommand = typeof PairGamesCommand.Type;

/** The games, the game's round after a move, or that the room is not open or the round full. */
export const PairGamesResult = Schema.TaggedUnion({
  Listed: { view: PairGamesResponse },
  Done: { round: PairGameRound },
  Refused: { reason: Schema.Literals(["NotOpen", "Full"]) },
});
export type PairGamesResult = typeof PairGamesResult.Type;

/** What a command did, for the room to tell the sockets. */
export interface PairGamesOutcome {
  readonly result: PairGamesResult;
  /** The move a command stored; a kept retry stores none. */
  readonly moved?: {
    readonly game: PairGameKind;
    readonly round: PairGameRoundId;
    readonly move: PairGameMove;
  };
}

/** Runs pair game commands against one room: load, decide, store, view. */
export class PairGamesRoom extends Context.Service<PairGamesRoom>()(
  "@billet/backend-pair-room/PairGamesRoom",
  {
    make: Effect.gen(function* () {
      const store = yield* PairGamesStore;
      const room = yield* RoomStore;
      const lock = yield* Semaphore.make(1);

      const done = (rows: ReadonlyArray<PairGameRow>, request: PairGameMoveRequest) =>
        PairGamesResult.cases.Done.make({
          round: pairGameRoundView(rows, request.game, request.round),
        });

      const run = (by: UserId, command: PairGamesCommand): Effect.Effect<PairGamesOutcome> =>
        Effect.gen(function* () {
          const state = yield* room.load;
          if (state._tag !== "Active" || !state.members.some((member) => member.user === by)) {
            return { result: PairGamesResult.cases.Refused.make({ reason: "NotOpen" }) };
          }
          const rows = yield* store.all;
          if (command._tag === "View") {
            return { result: PairGamesResult.cases.Listed.make({ view: pairGamesView(rows) }) };
          }
          const { _tag, ...request } = command;
          const inGame = rows.filter((row) => row.game === request.game);
          const at = yield* Clock.currentTimeMillis;
          const decision = decidePairGame(inGame, by, request, at);
          switch (decision._tag) {
            case "Keep":
              return { result: done(inGame, request) };
            case "Full":
              return { result: PairGamesResult.cases.Refused.make({ reason: "Full" }) };
            case "Start":
              yield* store.start(decision.write);
              return {
                result: done([decision.write], request),
                moved: { game: request.game, round: request.round, move: moveOf(decision.write) },
              };
            case "Append":
              yield* store.append(decision.write);
              return {
                result: done([...inGame, decision.write], request),
                moved: { game: request.game, round: request.round, move: moveOf(decision.write) },
              };
          }
        }).pipe(lock.withPermits(1));

      return { run, forget: store.forget.pipe(lock.withPermits(1)) };
    }),
  },
) {
  static readonly layer = Layer.effect(PairGamesRoom, PairGamesRoom.make);
}
