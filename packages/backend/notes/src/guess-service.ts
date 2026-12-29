import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { GuessResponse } from "@billet/contracts-http-api/guess";
import type { GuessCommand, GuessResult } from "@billet/backend-pair-room/guess";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { GuessRefused, NotesNotFound, NotesUnavailable } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/** Every call starts from the caller's pair in D1. No partner is `NotesNotFound`. */
export class GuessService extends Context.Service<
  GuessService,
  {
    readonly run: (
      userId: UserId,
      command: GuessCommand,
    ) => Effect.Effect<GuessResponse, NotesNotFound | NotesUnavailable | GuessRefused>;
  }
>()("@billet/backend-notes/GuessService") {
  static readonly layer: Layer.Layer<GuessService, never, PairingRepository | PairRooms | Metrics> =
    Layer.effect(
      GuessService,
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

        const answer = (result: GuessResult) => {
          if (result._tag === "Done") return Effect.succeed(result.view);
          switch (result.reason) {
            case "NotOpen":
              return Effect.fail(new NotesNotFound());
            case "RoundClosed":
            case "NotInRound":
            case "Answered":
              return Effect.fail(new GuessRefused({ reason: result.reason }));
          }
        };

        // Each partner's first answer starts the round and the answer that brings the reveal ends
        // it. Both partners, and a retry, record under the same keys, so each counts once.
        const recordRound = (userId: UserId, pairId: PairId, view: GuessResponse) => {
          const round = view.round.id;
          const names = [
            ...(view.answers.length === 1 ? (["GameStarted"] as const) : []),
            ...(view.reveal === undefined ? [] : (["GameFinished"] as const)),
          ];
          return metrics.recordMany(
            names.map((name) => ({
              userId,
              pairId,
              name,
              detail: "who-knows",
              onceKey: `who-knows:${name}:${pairId}:${round}`,
            })),
          );
        };

        const run = Effect.fn("GuessService.run")(function* (
          userId: UserId,
          command: GuessCommand,
        ) {
          const pairId = yield* pairOf(userId);
          const first = yield* rooms.guess(pairId, userId, command);
          const result =
            first._tag === "Refused" && first.reason === "NotOpen"
              ? yield* openRoom(pairId).pipe(Effect.andThen(rooms.guess(pairId, userId, command)))
              : first;
          const view = yield* answer(result);
          if (command._tag === "Answer") yield* recordRound(userId, pairId, view);
          return view;
        });

        return GuessService.of({ run });
      }),
    );
}
