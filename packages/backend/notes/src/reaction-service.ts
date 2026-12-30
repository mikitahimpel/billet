import { Context, Effect, Layer, Option } from "effect";
import type { UserId } from "@billet/contracts-domain/ids";
import type { NoteReaction } from "@billet/contracts-domain/reaction";
import type { ReactRequest } from "@billet/contracts-http-api/reaction";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidNote, NotesNotFound, NotesUnavailable } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

/** Every method starts from the caller's pair in D1, never from one the client names. */
export class ReactionService extends Context.Service<
  ReactionService,
  {
    /**
     * Unknown note or empty take-back: `NotesNotFound`; own or non-photo note: `InvalidNote`.
     */
    readonly react: (
      userId: UserId,
      request: ReactRequest,
    ) => Effect.Effect<NoteReaction, NotesNotFound | InvalidNote | NotesUnavailable>;
    readonly list: (
      userId: UserId,
      afterRev: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<NoteReaction>, NotesNotFound | NotesUnavailable>;
  }
>()("@billet/backend-notes/ReactionService") {
  static readonly layer: Layer.Layer<
    ReactionService,
    never,
    PairingRepository | PairRooms | Metrics
  > = Layer.effect(
    ReactionService,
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

      const react = Effect.fn("ReactionService.react")(function* (
        userId: UserId,
        request: ReactRequest,
      ): Effect.fn.Return<NoteReaction, NotesNotFound | InvalidNote | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const decision = yield* rooms.react(pairId, userId, request);
        if (decision._tag === "Rejected") {
          switch (decision.rejection._tag) {
            // No room yet means no photo yet.
            case "RoomNotOpen":
            case "NoteNotFound":
            case "NoReaction":
              return yield* Effect.fail(new NotesNotFound());
            case "OwnNote":
            case "NotReactable":
              return yield* Effect.fail(new InvalidNote());
            case "NotAMember":
            case "DuplicateMember":
            case "RoomAlreadyOpen":
            case "CatNotAdopted":
            case "CatEntryIdTaken":
            case "InkNotOwned":
            case "PostageNotOwned":
            case "NotEnoughCoins":
            case "PriceChanged":
            case "AlreadyOwned":
            case "NotSold":
            case "OfferOwned":
            case "NotOffered":
            case "NeedsPlus":
            case "GiftTaken":
            case "CollectionIncomplete":
            case "LayoutRefused":
            case "BonusTaken":
            case "ListNotFound":
            case "ListItemNotFound":
            case "MoodNoteTooLong":
            case "RoomJournalsGame":
            case "StreakNotRestorable":
              return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-reaction" }));
          }
        }
        const reaction = decision.outputs.flatMap((output) =>
          output._tag === "ReactionSet" || output._tag === "ReactionRepeated"
            ? [output.reaction]
            : [],
        )[0];
        if (reaction === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "reaction-not-set" }));
        }
        // A repeat or a reaction taken back is no new answer to the note.
        const isNew = decision.outputs.some(({ _tag }) => _tag === "ReactionSet");
        if (isNew && reaction.reaction !== undefined) {
          yield* metrics.record({ userId, pairId, name: "NoteReacted", detail: reaction.reaction });
        }
        return reaction;
      });

      const list = Effect.fn("ReactionService.list")(function* (
        userId: UserId,
        afterRev: number,
        limit: number,
      ) {
        return yield* rooms.reactions(yield* pairOf(userId), afterRev, limit);
      });

      return ReactionService.of({ react, list });
    }),
  );
}
