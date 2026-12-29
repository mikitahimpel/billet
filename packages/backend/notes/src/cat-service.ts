import { Context, Effect, Layer, Option, Schema } from "effect";
import { SecureRandom } from "effect/crypto";
import { type CatEntry, NatureSeed } from "@billet/contracts-domain/cat";
import { isGameKind } from "@billet/contracts-domain/metrics";
import type { UserId } from "@billet/contracts-domain/ids";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type {
  CatResponse,
  RecordCatEventRequest,
  RecordCatEventResponse,
  SaveCatRequest,
} from "@billet/contracts-http-api/cat";
import { Metrics } from "@billet/backend-metrics/metrics";
import { PairingRepository } from "@billet/backend-pairing/pairing-repository";
import type { RoomDecision } from "@billet/backend-pair-room/room-decision";
import { annotateRefs } from "@billet/backend-observability/opaque-ref";
import { InvalidNote, NotesNotFound, NotesUnavailable } from "./notes-error.ts";
import { PairRooms } from "./pair-rooms.ts";

const directoryUnavailable = () => new NotesUnavailable({ reason: "directory-unavailable" });

const isNotOpen = (decision: RoomDecision) =>
  decision._tag === "Rejected" && decision.rejection._tag === "RoomNotOpen";

const decodeSeed = Schema.decodeSync(NatureSeed);

/** Eight random bytes as a nonzero UInt64 in decimal. */
const seedFrom = (bytes: Uint8Array): NatureSeed => {
  let value = 0n;
  for (const byte of bytes) value = (value << 8n) | BigInt(byte);
  return decodeSeed(String(value === 0n ? 1n : value));
};

/** Every method starts from the caller's pair in D1, not the client's. See docs/cat-state.md. */
export class CatService extends Context.Service<
  CatService,
  {
    readonly read: (userId: UserId) => Effect.Effect<CatResponse, NotesNotFound | NotesUnavailable>;
    /** Adopts the cat the first time, then renames it or changes its look. */
    readonly save: (
      userId: UserId,
      request: SaveCatRequest,
    ) => Effect.Effect<CatResponse, NotesNotFound | NotesUnavailable>;
    /** Appends one entry, or answers with the one already stored under its `id`. */
    readonly record: (
      userId: UserId,
      request: RecordCatEventRequest,
    ) => Effect.Effect<RecordCatEventResponse, NotesNotFound | InvalidNote | NotesUnavailable>;
    readonly journal: (
      userId: UserId,
      afterSeq: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<CatEntry>, NotesNotFound | NotesUnavailable>;
    /** Whether the cat may nudge the caller when they stay away (docs/cat-nudge.md). */
    readonly setNudges: (
      userId: UserId,
      on: boolean,
    ) => Effect.Effect<void, NotesNotFound | NotesUnavailable>;
  }
>()("@billet/backend-notes/CatService") {
  static readonly layer: Layer.Layer<
    CatService,
    never,
    PairingRepository | PairRooms | SecureRandom.SecureRandom | Metrics
  > = Layer.effect(
    CatService,
    Effect.gen(function* () {
      const pairing = yield* PairingRepository;
      const rooms = yield* PairRooms;
      const random = yield* SecureRandom.SecureRandom;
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

      // Pairing never reaches the room, so the first note or the first look at the cat opens it.
      const openRoom = Effect.fn("CatService.openRoom")(function* (pairId: PairId) {
        const [first, second] = yield* pairing
          .findMembers(pairId)
          .pipe(Effect.mapError(directoryUnavailable));
        if (first === undefined || second === undefined) {
          return yield* Effect.fail(new NotesNotFound());
        }
        yield* rooms.open(pairId, [first, second]);
      });

      const view = Effect.fn("CatService.view")(function* (pairId: PairId) {
        const now = yield* rooms.cat(pairId);
        if (now !== null) return now;
        yield* openRoom(pairId);
        const opened = yield* rooms.cat(pairId);
        if (opened === null)
          return yield* Effect.fail(new NotesUnavailable({ reason: "room-not-open" }));
        return opened;
      });

      const read = Effect.fn("CatService.read")(function* (userId: UserId) {
        return yield* view(yield* pairOf(userId));
      });

      const save = Effect.fn("CatService.save")(function* (
        userId: UserId,
        request: SaveCatRequest,
      ) {
        const pairId = yield* pairOf(userId);
        const seed = seedFrom(yield* random.randomBytes(8));
        const attempt = yield* rooms.saveCat(pairId, userId, request, seed);
        const decision = isNotOpen(attempt)
          ? yield* openRoom(pairId).pipe(
              Effect.andThen(rooms.saveCat(pairId, userId, request, seed)),
            )
          : attempt;
        if (decision._tag === "Rejected") {
          return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-cat" }));
        }
        return yield* view(pairId);
      });

      // A care game or a cooked dish, once per journal entry. An unknown game id names nothing.
      const recordGame = (userId: UserId, pairId: PairId, entry: CatEntry) => {
        const event = entry.event;
        if (event._tag !== "GamePlayed" || !isGameKind(event.game)) return Effect.void;
        return metrics.record({
          userId,
          pairId,
          name: "GameFinished",
          detail: event.game,
          onceKey: `cat-entry:${pairId}:${entry.id}`,
        });
      };

      const record = Effect.fn("CatService.record")(function* (
        userId: UserId,
        request: RecordCatEventRequest,
      ): Effect.fn.Return<RecordCatEventResponse, NotesNotFound | InvalidNote | NotesUnavailable> {
        const pairId = yield* pairOf(userId);
        const decision = yield* rooms.recordCatEvent(pairId, userId, request);
        if (decision._tag === "Rejected") {
          switch (decision.rejection._tag) {
            // No room yet means no cat yet: there is nothing to care for.
            case "RoomNotOpen":
            case "CatNotAdopted":
              return yield* Effect.fail(new NotesNotFound());
            case "CatEntryIdTaken":
            case "RoomJournalsGame":
            case "StreakNotRestorable":
              return yield* Effect.fail(new InvalidNote());
            case "NotAMember":
            case "DuplicateMember":
            case "RoomAlreadyOpen":
            case "InkNotOwned":
            case "PostageNotOwned":
            case "NotEnoughCoins":
            case "PriceChanged":
            case "AlreadyOwned":
            case "NotSold":
            case "OfferOwned":
            case "NotOffered":
            case "NoteNotFound":
            case "OwnNote":
            case "NotReactable":
            case "NoReaction":
            case "GiftTaken":
            case "CollectionIncomplete":
            case "LayoutRefused":
            case "BonusTaken":
            case "ListNotFound":
            case "ListItemNotFound":
            case "MoodNoteTooLong":
              return yield* Effect.fail(new NotesUnavailable({ reason: "room-refused-cat-event" }));
          }
        }
        const entry = decision.outputs.flatMap((output) =>
          output._tag === "CatEntryAppended" || output._tag === "CatEntryRepeated"
            ? [output.entry]
            : [],
        )[0];
        if (entry === undefined) {
          return yield* Effect.fail(new NotesUnavailable({ reason: "cat-entry-not-appended" }));
        }
        yield* recordGame(userId, pairId, entry);
        const { temper, needs } = yield* view(pairId);
        return { entry, temper, needs };
      });

      const journal = Effect.fn("CatService.journal")(function* (
        userId: UserId,
        afterSeq: number,
        limit: number,
      ) {
        return yield* rooms.catJournal(yield* pairOf(userId), afterSeq, limit);
      });

      const setNudges = Effect.fn("CatService.setNudges")(function* (userId: UserId, on: boolean) {
        const pairId = yield* pairOf(userId);
        const attempt = yield* rooms.setCatNudges(pairId, userId, on);
        const saved =
          attempt === "RoomNotOpen"
            ? yield* openRoom(pairId).pipe(Effect.andThen(rooms.setCatNudges(pairId, userId, on)))
            : attempt;
        switch (saved) {
          case "Saved":
            return;
          // The directory and the room disagree on who is in the pair.
          case "NotAMember":
          case "RoomNotOpen":
            return yield* Effect.fail(new NotesNotFound());
        }
      });

      return CatService.of({ read, save, record, journal, setNudges });
    }),
  );
}
