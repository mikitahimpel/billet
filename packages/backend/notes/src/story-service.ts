import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { StoryResponse } from "@billet/contracts-http-api/story";
import type { StoryCommand, StoryResult } from "@billet/backend-pair-room/story";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidStory, NotesNotFound, NotesUnavailable, PlusNeeded } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";
import { PlayAccess, playPassFor } from "./play-access.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/** Every call starts from the caller's pair in D1. No partner is `NotesNotFound`. */
export class StoryService extends Context.Service<
  StoryService,
  {
    /** `appVersion` decides, with the pair's Plus, whether a mark may begin a new case. */
    readonly run: (
      userId: UserId,
      command: StoryCommand,
      appVersion: string,
    ) => Effect.Effect<StoryResponse, NotesNotFound | InvalidStory | PlusNeeded | NotesUnavailable>;
  }
>()("@billet/backend-notes/StoryService") {
  static readonly layer: Layer.Layer<
    StoryService,
    never,
    PairingRepository | PairRooms | PlayAccess
  > = Layer.effect(
    StoryService,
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

      const answer = (result: StoryResult) => {
        switch (result._tag) {
          case "Done":
            return Effect.succeed(result.view);
          case "Refused":
            switch (result.reason) {
              case "Full":
                return Effect.fail(new InvalidStory());
              case "NeedsPlus":
                return Effect.fail(new PlusNeeded());
              case "NotOpen":
                return Effect.fail(new NotesNotFound());
            }
        }
      };

      const withPass = (pairId: PairId, userId: UserId, command: StoryCommand, version: string) =>
        command._tag === "Mark"
          ? playPassFor(access, userId, pairId, version).pipe(
              Effect.map((pass): StoryCommand => ({ ...command, pass })),
            )
          : Effect.succeed(command);

      const run = Effect.fn("StoryService.run")(function* (
        userId: UserId,
        command: StoryCommand,
        appVersion: string,
      ) {
        const pairId = yield* pairOf(userId);
        const passed = yield* withPass(pairId, userId, command, appVersion);
        const first = yield* rooms.story(pairId, userId, passed);
        if (first._tag === "Refused" && first.reason === "NotOpen") {
          yield* openRoom(pairId);
          return yield* answer(yield* rooms.story(pairId, userId, passed));
        }
        return yield* answer(first);
      });

      return StoryService.of({ run });
    }),
  );
}
