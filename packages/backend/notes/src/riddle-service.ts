import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { Riddle } from "@billet/contracts-domain/riddle";
import type { RiddlesResponse } from "@billet/contracts-http-api/riddle";
import type { RiddleCommand, RiddleResult } from "@billet/backend-pair-room/riddle";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidNote, NotesNotFound, NotesUnavailable, RiddleRefused } from "./notes-error.ts";
import { MediaStore } from "./media-store.ts";
import { belongsTo, compactFits } from "./notes-service.ts";
import { PairRooms } from "./pair-rooms.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/** What the routes answer: the riddles, or one riddle with a try's result. */
export type RiddleAnswer =
  | { readonly _tag: "Listed"; readonly view: RiddlesResponse }
  | { readonly _tag: "Changed"; readonly riddle: Riddle; readonly right?: boolean };

/** Every call starts from the caller's pair in D1. No partner is `NotesNotFound`. */
export class RiddleService extends Context.Service<
  RiddleService,
  {
    readonly run: (
      userId: UserId,
      command: RiddleCommand,
    ) => Effect.Effect<
      RiddleAnswer,
      NotesNotFound | NotesUnavailable | RiddleRefused | InvalidNote
    >;
  }
>()("@billet/backend-notes/RiddleService") {
  static readonly layer: Layer.Layer<
    RiddleService,
    never,
    PairingRepository | PairRooms | MediaStore | Metrics
  > = Layer.effect(
    RiddleService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const rooms = yield* PairRooms;
      const media = yield* MediaStore;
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

      const answer = (result: RiddleResult) => {
        switch (result._tag) {
          case "Listed":
          case "Changed":
            return Effect.succeed(result);
          case "Refused":
            return result.reason === "NotOpen"
              ? Effect.fail(new NotesNotFound())
              : Effect.fail(new RiddleRefused({ reason: result.reason }));
        }
      };

      // A sent drawing starts a round and a solve or a give-up ends it. A retry answers with the
      // same riddle, under the same key, so it counts once.
      const recordRound = (
        userId: UserId,
        pairId: PairId,
        command: RiddleCommand,
        answer: RiddleAnswer,
      ) => {
        if (answer._tag !== "Changed") return Effect.void;
        const { id, state } = answer.riddle;
        const ended = state._tag !== "Open";
        if (command._tag !== "Send" && !ended) return Effect.void;
        const name = ended ? "GameFinished" : "GameStarted";
        return metrics.record({
          userId,
          pairId,
          name,
          detail: "draw-guess",
          onceKey: `draw-guess:${name}:${pairId}:${id}`,
        });
      };

      const run = Effect.fn("RiddleService.run")(function* (
        userId: UserId,
        command: RiddleCommand,
      ) {
        const pairId = yield* pairOf(userId);
        // A drawing is held to the same rules as a drawing note: the compact budget, and an image
        // already uploaded under the pair's own prefix.
        if (command._tag === "Send") {
          if (!compactFits(command.compact)) return yield* Effect.fail(new InvalidNote());
          if (!belongsTo(pairId, command.image) || !(yield* media.has(command.image))) {
            return yield* Effect.fail(new NotesNotFound());
          }
        }
        const first = yield* rooms.riddle(pairId, userId, command);
        const result =
          first._tag === "Refused" && first.reason === "NotOpen"
            ? yield* openRoom(pairId).pipe(Effect.andThen(rooms.riddle(pairId, userId, command)))
            : first;
        const riddle = yield* answer(result);
        yield* recordRound(userId, pairId, command, riddle);
        return riddle;
      });

      return RiddleService.of({ run });
    }),
  );
}
