import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { PairGameRound } from "@billet/contracts-domain/pair-game";
import type { PairGameMoveRequest, PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import type { PairGamesCommand, PairGamesResult } from "@billet/backend-pair-room/pair-games";
import { playGameOfPairGame } from "@billet/backend-pair-room/play";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidPairGame, NotesNotFound, NotesUnavailable, PlusNeeded } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";
import { PlayAccess, playPassFor } from "./play-access.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

type PairGamesFailure = NotesNotFound | InvalidPairGame | PlusNeeded | NotesUnavailable;

/** Every call starts from the caller's pair in D1. No partner is `NotesNotFound`. */
export class PairGamesService extends Context.Service<
  PairGamesService,
  {
    readonly rounds: (userId: UserId) => Effect.Effect<PairGamesResponse, PairGamesFailure>;
    /** `appVersion` decides, with the pair's Plus, whether a new round of a Plus game may start. */
    readonly move: (
      userId: UserId,
      request: PairGameMoveRequest,
      appVersion: string,
    ) => Effect.Effect<PairGameRound, PairGamesFailure>;
  }
>()("@billet/backend-notes/PairGamesService") {
  static readonly layer: Layer.Layer<
    PairGamesService,
    never,
    PairingRepository | PairRooms | PlayAccess | Metrics
  > = Layer.effect(
    PairGamesService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const rooms = yield* PairRooms;
      const access = yield* PlayAccess;
      const metrics = yield* Metrics;

      const pairOf = (userId: UserId) =>
        pairing.findPair(userId).pipe(
          Effect.mapError(directoryUnavailable),
          Effect.flatMap(
            Option.match({
              onNone: () => Effect.fail(new NotesNotFound()),
              onSome: (pairId) => Effect.as(annotateRefs({ pair: pairId }), pairId),
            }),
          ),
        );

      // Pairing never reaches the room, so the first call of a pair opens it.
      const openRoom = (pairId: PairId) =>
        Effect.gen(function* () {
          const [first, second] = yield* pairing
            .findMembers(pairId)
            .pipe(Effect.mapError(directoryUnavailable));
          if (first === undefined || second === undefined) {
            return yield* Effect.fail(new NotesNotFound());
          }
          yield* rooms.open(pairId, [first, second]);
        });

      const runIn = Effect.fn("PairGamesService.run")(function* (
        pairId: PairId,
        userId: UserId,
        command: PairGamesCommand,
      ) {
        const first = yield* rooms.pairGames(pairId, userId, command);
        if (first._tag === "Refused" && first.reason === "NotOpen") {
          yield* openRoom(pairId);
          return yield* rooms.pairGames(pairId, userId, command);
        }
        return first;
      });

      const refusal = (result: PairGamesResult) => {
        if (result._tag !== "Refused") return new NotesNotFound();
        switch (result.reason) {
          case "Full":
            return new InvalidPairGame();
          case "NeedsPlus":
            return new PlusNeeded();
          case "NotOpen":
            return new NotesNotFound();
        }
      };

      const rounds = (userId: UserId) =>
        pairOf(userId).pipe(
          Effect.flatMap((pairId) => runIn(pairId, userId, { _tag: "View" })),
          Effect.flatMap((result) =>
            result._tag === "Listed" ? Effect.succeed(result.view) : Effect.fail(refusal(result)),
          ),
        );

      // The server knows no game's rules, so it sees a round begin but never end. A start the
      // partner already made, or a retry, names the same round and counts for nothing.
      const recordStart = (
        userId: UserId,
        pairId: PairId,
        request: PairGameMoveRequest,
        round: PairGameRound,
      ) =>
        request.kind === "start" && round.round === request.round
          ? metrics.record({
              userId,
              pairId,
              name: "GameStarted",
              detail: request.game,
              onceKey: `pair-game:${pairId}:${request.game}:${request.round}`,
            })
          : Effect.void;

      // Only a start of a Plus game asks for the pass, so a move costs no flag or Plus read.
      const move = Effect.fn("PairGamesService.move")(function* (
        userId: UserId,
        request: PairGameMoveRequest,
        appVersion: string,
      ) {
        const pairId = yield* pairOf(userId);
        const metered = request.kind === "start" && playGameOfPairGame(request.game) !== undefined;
        const pass = metered ? yield* playPassFor(access, userId, pairId, appVersion) : undefined;
        const command: PairGamesCommand = {
          _tag: "Move",
          ...request,
          ...(pass === undefined ? {} : { pass }),
        };
        const result = yield* runIn(pairId, userId, command);
        if (result._tag !== "Done") return yield* Effect.fail(refusal(result));
        yield* recordStart(userId, pairId, request, result.round);
        return result.round;
      });

      return PairGamesService.of({ rounds, move });
    }),
  );
}
