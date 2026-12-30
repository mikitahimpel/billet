import { Context, type Effect } from "effect";
import type { ActivityCursor } from "@billet/contracts-domain/activity";
import type { CatEntry, NatureSeed } from "@billet/contracts-domain/cat";
import type { ActivityResponse } from "@billet/contracts-http-api/activity";
import type { CoinEntryId, EarnEvent } from "@billet/contracts-domain/coins";
import type { IdempotencyKey, UserId } from "@billet/contracts-domain/ids";
import type { InkId } from "@billet/contracts-domain/inks";
import type { PostageId } from "@billet/contracts-domain/postage";
import type { PairId } from "@billet/contracts-domain/pair-id";
import type { LayoutChange } from "@billet/contracts-domain/decor";
import type { CollectionId, RoomItemId, ShopOffer } from "@billet/contracts-domain/shop";
import type { PriceTerms } from "@billet/contracts-domain/shop-catalog";
import type {
  CatResponse,
  RecordCatEventRequest,
  SaveCatRequest,
} from "@billet/contracts-http-api/cat";
import type { CoinsResponse } from "@billet/contracts-http-api/coins";
import type { SendNoteRequest } from "@billet/contracts-http-api/note";
import type { ShopResponse } from "@billet/contracts-http-api/shop";
import type { ReactRequest } from "@billet/contracts-http-api/reaction";
import type { NoteReaction } from "@billet/contracts-domain/reaction";
import type { MoodCheckIn } from "@billet/contracts-domain/mood";
import type { SetMoodRequest } from "@billet/contracts-http-api/mood";
import type { LoveStreak } from "@billet/contracts-domain/streak";
import type {
  RecordStreakDayRequest,
  RestoreStreakRequest,
} from "@billet/contracts-http-api/streak";
import type { GiftCommand, GiftsResult } from "@billet/backend-pair-room/gifts";
import type { PickTonightCommand, PickTonightResult } from "@billet/backend-pair-room/pick-tonight";
import type { GuessCommand, GuessResult } from "@billet/backend-pair-room/guess";
import type { RiddleCommand, RiddleResult } from "@billet/backend-pair-room/riddle";
import type { SchoolCommand, SchoolResult } from "@billet/backend-pair-room/school";
import type { StoryCommand, StoryResult } from "@billet/backend-pair-room/story";
import type { PairGamesCommand, PairGamesResult } from "@billet/backend-pair-room/pair-games";
import type { PlayCommand, PlayPass, PlayResult } from "@billet/backend-pair-room/play";
import type { ListsResult } from "@billet/backend-pair-room/lists";
import type { CatNudgesSaved } from "@billet/backend-pair-room/cat-nudge";
import type { ChangeListRequest } from "@billet/contracts-http-api/lists";
import type { RoomJoin } from "@billet/backend-pair-room/room-command";
import type { RoomDecision } from "@billet/backend-pair-room/room-decision";
import type { PurchaseCredit } from "@billet/backend-pair-room/room-service";
import type { SequencedNote } from "@billet/backend-pair-room/room-state";
import type { NotesUnavailable } from "./notes-error.ts";

/** Reaches the `PairRoom` of a couple. Failing to reach it is `NotesUnavailable`. */
export class PairRooms extends Context.Service<
  PairRooms,
  {
    /**
     * `joined` is who claimed the invite, and when: pairing passes it, a lazy open does not.
     * `welcomed`: both members had welcome coins in an earlier room, so this one gives none.
     */
    readonly open: (
      pairId: PairId,
      members: readonly [UserId, UserId],
      joined?: RoomJoin,
      welcomed?: boolean,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    readonly sendNote: (
      pairId: PairId,
      author: UserId,
      request: SendNoteRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** The ink colours the pair bought, in the order it got them. Never the free ink. */
    readonly inks: (pairId: PairId) => Effect.Effect<ReadonlyArray<InkId>, NotesUnavailable>;
    /** Gives the pair room pieces it does not have yet. Safe to repeat. */
    readonly grantItems: (
      pairId: PairId,
      items: ReadonlyArray<RoomItemId>,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Gives the pair stamps and seals it does not have yet. Safe to repeat. */
    readonly grantPostage: (
      pairId: PairId,
      postage: ReadonlyArray<PostageId>,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Gives the pair ink colours it does not have yet. Safe to repeat. */
    readonly grantInks: (
      pairId: PairId,
      inks: ReadonlyArray<InkId>,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Oldest first; null while the room isn't open. Owed welcome coins land first. */
    readonly coins: (
      pairId: PairId,
      after: CoinEntryId | undefined,
      limit: number,
    ) => Effect.Effect<CoinsResponse | null, NotesUnavailable>;
    /** Buys one ink with the pair's coins, once per `id`. */
    readonly buy: (
      pairId: PairId,
      by: UserId,
      id: IdempotencyKey,
      ink: InkId,
      terms?: PriceTerms,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Null while the room isn't open. Owed welcome coins land first. */
    readonly shop: (pairId: PairId) => Effect.Effect<ShopResponse | null, NotesUnavailable>;
    /** Once per `id`, on the day `utcOffsetSeconds` from UTC (absent: the cat's, else UTC). */
    readonly order: (
      pairId: PairId,
      by: UserId,
      id: IdempotencyKey,
      offer: ShopOffer,
      utcOffsetSeconds?: number,
      terms?: PriceTerms,
      pass?: PlayPass,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Opens the pair's gift of the local day, once a day for the pair. */
    readonly openGift: (
      pairId: PairId,
      by: UserId,
      utcOffsetSeconds: number | undefined,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Collects a complete collection's bonus, once. */
    readonly claimBonus: (
      pairId: PairId,
      by: UserId,
      collection: CollectionId,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Pays something the couple did in the app, once per ref and within the day's cap. */
    readonly earn: (
      pairId: PairId,
      by: UserId,
      event: EarnEvent,
      utcOffsetSeconds: number | undefined,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Pays in or takes back coins bought with money, once per entry id. */
    readonly creditPurchase: (
      pairId: PairId,
      credit: PurchaseCredit,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    readonly changeLayout: (
      pairId: PairId,
      by: UserId,
      id: IdempotencyKey,
      change: LayoutChange,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    readonly setWish: (
      pairId: PairId,
      by: UserId,
      item: RoomItemId,
      wished: boolean,
      offered?: boolean,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    readonly notesAfter: (
      pairId: PairId,
      afterSeq: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<SequencedNote>, NotesUnavailable>;
    /** Deletes `user`'s notes (returned), the cat and journal; closes sockets. Safe to repeat. */
    readonly forgetMember: (
      pairId: PairId,
      user: UserId,
    ) => Effect.Effect<ReadonlyArray<SequencedNote>, NotesUnavailable>;
    /** Deletes everything in the room, wallet included, and closes its sockets. Safe to repeat. */
    readonly destroy: (pairId: PairId) => Effect.Effect<void, NotesUnavailable>;
    /** Closes the room's open sockets, as the pair has ended. Safe to repeat. */
    readonly endSessions: (pairId: PairId) => Effect.Effect<void, NotesUnavailable>;
    /** Adopts the cat, or renames it. `natureSeed` is used only by the adoption. */
    readonly saveCat: (
      pairId: PairId,
      user: UserId,
      request: SaveCatRequest,
      natureSeed: NatureSeed,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    readonly recordCatEvent: (
      pairId: PairId,
      user: UserId,
      request: RecordCatEventRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** The cat now, or null while the room is not open. */
    readonly cat: (pairId: PairId) => Effect.Effect<CatResponse | null, NotesUnavailable>;
    readonly catJournal: (
      pairId: PairId,
      afterSeq: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<CatEntry>, NotesUnavailable>;
    /** Turns the cat's nudges to `user` on or off (docs/cat-nudge.md). */
    readonly setCatNudges: (
      pairId: PairId,
      user: UserId,
      on: boolean,
    ) => Effect.Effect<CatNudgesSaved, NotesUnavailable>;
    /** One page of the Inbox as `caller` sees it. A room not opened yet has none. */
    readonly activity: (
      pairId: PairId,
      caller: UserId,
      before: ActivityCursor | undefined,
      limit: number,
    ) => Effect.Effect<ActivityResponse, NotesUnavailable>;
    /** Sets or takes back `by`'s reaction to one of the partner's photos. */
    readonly react: (
      pairId: PairId,
      by: UserId,
      request: ReactRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Reaction changes with `rev` above `afterRev`, oldest first. */
    readonly reactions: (
      pairId: PairId,
      afterRev: number,
      limit: number,
    ) => Effect.Effect<ReadonlyArray<NoteReaction>, NotesUnavailable>;
    readonly setMood: (
      pairId: PairId,
      by: UserId,
      request: SetMoodRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Each member's latest check-in. A room not opened yet has none. */
    readonly moods: (pairId: PairId) => Effect.Effect<ReadonlyArray<MoodCheckIn>, NotesUnavailable>;
    readonly recordStreakDay: (
      pairId: PairId,
      by: UserId,
      request: RecordStreakDayRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** Brings back the pair's streak after one missed day. */
    readonly restoreStreak: (
      pairId: PairId,
      by: UserId,
      request: RestoreStreakRequest,
    ) => Effect.Effect<RoomDecision, NotesUnavailable>;
    /** The pair's streak; null while the room is not open. */
    readonly streak: (pairId: PairId) => Effect.Effect<LoveStreak | null, NotesUnavailable>;
    /** Runs one gift command for `by`: see `GiftsRoom`. */
    readonly gifts: (
      pairId: PairId,
      by: UserId,
      command: GiftCommand,
    ) => Effect.Effect<GiftsResult, NotesUnavailable>;
    /** Runs one Pick tonight command for `by`: see `PickTonightRoom`. */
    readonly pickTonight: (
      pairId: PairId,
      by: UserId,
      command: PickTonightCommand,
    ) => Effect.Effect<PickTonightResult, NotesUnavailable>;
    /** Runs one draw-guess command for `by`: see `RiddleRoom`. */
    readonly riddle: (
      pairId: PairId,
      by: UserId,
      command: RiddleCommand,
    ) => Effect.Effect<RiddleResult, NotesUnavailable>;
    /** Runs one Who knows who command for `by`: see `GuessRoom`. */
    readonly guess: (
      pairId: PairId,
      by: UserId,
      command: GuessCommand,
    ) => Effect.Effect<GuessResult, NotesUnavailable>;
    /** Runs one school command for `by`: see `SchoolRoom`. */
    readonly school: (
      pairId: PairId,
      by: UserId,
      command: SchoolCommand,
    ) => Effect.Effect<SchoolResult, NotesUnavailable>;
    /** Runs one story command for `by`: see `StoryRoom`. */
    readonly story: (
      pairId: PairId,
      by: UserId,
      command: StoryCommand,
    ) => Effect.Effect<StoryResult, NotesUnavailable>;
    /** Runs one pair game command for `by`: see `PairGamesRoom`. */
    readonly pairGames: (
      pairId: PairId,
      by: UserId,
      command: PairGamesCommand,
    ) => Effect.Effect<PairGamesResult, NotesUnavailable>;
    /** Runs one command on the pair's free games for `by`: see `PlayRoom`. */
    readonly play: (
      pairId: PairId,
      by: UserId,
      command: PlayCommand,
    ) => Effect.Effect<PlayResult, NotesUnavailable>;
    /** The pair's lists for `by`, after `request` when there is one. */
    readonly lists: (
      pairId: PairId,
      by: UserId,
      request: ChangeListRequest | undefined,
    ) => Effect.Effect<ListsResult, NotesUnavailable>;
    /** Moves `user`'s read mark up to `upTo` and answers their unread count. */
    readonly markActivityRead: (
      pairId: PairId,
      user: UserId,
      upTo: ActivityCursor,
    ) => Effect.Effect<number, NotesUnavailable>;
  }
>()("@billet/backend-notes/PairRooms") {}
