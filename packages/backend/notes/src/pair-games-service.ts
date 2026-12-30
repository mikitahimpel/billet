import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { PairGameRound } from "@billet/contracts-domain/pair-game";
import type { PairGameMoveRequest, PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import type { PairGamesCommand, PairGamesResult } from "@billet/backend-pair-room/pair-games";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidPairGame, NotesNotFound, NotesUnavailable } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

type PairGamesFailure = NotesNotFound | InvalidPairGame | NotesUnavailable;

/** Every call starts from the caller's pair in D1. No partner is `NotesNotFound`. */
export class PairGamesService extends Context.Service<
  PairGamesService,
  {
    readonly rounds: (userId: UserId) => Effect.Effect<PairGamesResponse, PairGamesFailure>;
    readonly move: (
      userId: UserId,
      request: PairGameMoveRequest,
    ) => Effect.Effect<PairGameRound, PairGamesFailure>;
  }
>()("@billet/backend-notes/PairGamesService") {
  static readonly layer: Layer.Layer<
    PairGamesService,
    never,
    PairingRepository | PairRooms | Metrics
  > = Layer.effect(
    PairGamesService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const rooms = yield* PairRooms;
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

      const run = Effect.fn("PairGamesService.run")(function* (
        userId: UserId,
        command: PairGamesCommand,
      ) {
        const pairId = yield* pairOf(userId);
        const first = yield* rooms.pairGames(pairId, userId, command);
        if (first._tag === "Refused" && first.reason === "NotOpen") {
          yield* openRoom(pairId);
          return yield* rooms.pairGames(pairId, userId, command);
        }
        return first;
      });

      const refusal = (result: PairGamesResult) =>
        result._tag === "Refused" && result.reason === "Full"
          ? new InvalidPairGame()
          : new NotesNotFound();

      const rounds = (userId: UserId) =>
        run(userId, { _tag: "View" }).pipe(
          Effect.flatMap((result) =>
            result._tag === "Listed" ? Effect.succeed(result.view) : Effect.fail(refusal(result)),
          ),
        );

      // The server knows no game's rules, so it sees a round begin but never end. A start the
      // partner already made, or a retry, names the same round and counts for nothing.
      const recordStart = (userId: UserId, request: PairGameMoveRequest, round: PairGameRound) =>
        request.kind === "start" && round.round === request.round
          ? pairOf(userId).pipe(
              Effect.flatMap((pairId) =>
                metrics.record({
                  userId,
                  pairId,
                  name: "GameStarted",
                  detail: request.game,
                  onceKey: `pair-game:${pairId}:${request.game}:${request.round}`,
                }),
              ),
            )
          : Effect.void;

      const move = (userId: UserId, request: PairGameMoveRequest) =>
        run(userId, { _tag: "Move", ...request }).pipe(
          Effect.flatMap((result) =>
            result._tag === "Done" ? Effect.succeed(result.round) : Effect.fail(refusal(result)),
          ),
          Effect.tap((round) => recordStart(userId, request, round)),
        );

      return PairGamesService.of({ rounds, move });
    }),
  );
}
