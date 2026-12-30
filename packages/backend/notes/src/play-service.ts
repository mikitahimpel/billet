import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import { PlayGame, type PlayResponse } from "@billet/contracts-http-api/play";
import { playAccessOf, playKitchenOf, type PlayResult } from "@billet/backend-pair-room/play";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { NotesNotFound, NotesUnavailable } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";
import { PlayAccess } from "./play-access.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/**
 * The chest's Plus games and the kitchen's Plus items for the caller's pair. No partner, or the
 * place off, is `NotesNotFound`.
 */
export class PlayService extends Context.Service<
  PlayService,
  {
    readonly view: (
      userId: UserId,
      appVersion: string,
    ) => Effect.Effect<PlayResponse, NotesNotFound | NotesUnavailable>;
  }
>()("@billet/backend-notes/PlayService") {
  static readonly layer: Layer.Layer<
    PlayService,
    never,
    PairingRepository | PairRooms | PlayAccess
  > = Layer.effect(
    PlayService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const rooms = yield* PairRooms;
      const access = yield* PlayAccess;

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

      const usedIn = Effect.fn("PlayService.used")(function* (pairId: PairId, userId: UserId) {
        const first = yield* rooms.play(pairId, userId, { _tag: "View" });
        const result: PlayResult =
          first._tag === "Refused" && first.reason === "NotOpen"
            ? yield* openRoom(pairId).pipe(
                Effect.andThen(rooms.play(pairId, userId, { _tag: "View" })),
              )
            : first;
        if (result._tag !== "Used") return yield* Effect.fail(new NotesNotFound());
        return new Set(result.games);
      });

      const view = Effect.fn("PlayService.view")(function* (userId: UserId, appVersion: string) {
        const pairId = yield* pairOf(userId);
        const open = yield* access.open(pairId, appVersion);
        if (!open) return yield* Effect.fail(new NotesNotFound());
        const plus = yield* access.plusFor(userId, pairId, appVersion);
        const used = yield* usedIn(pairId, userId);
        const games = PlayGame.literals.map((game) => ({
          game,
          access: playAccessOf(plus, used.has(game)),
        }));
        // The room is open by now (`usedIn` opens it), so its shop answers with what the pair bought.
        const shop = yield* rooms.shop(pairId);
        return { plus, games, kitchen: playKitchenOf(plus, shop?.appliances ?? []) };
      });

      return PlayService.of({ view });
    }),
  );
}
