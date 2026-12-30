import { Schema } from "effect";
import {
  CatEvent,
  CatLook,
  CatName,
  CatPronouns,
  NatureSeed,
  UtcOffsetSeconds,
} from "@billet/contracts-domain/cat";
import { CoinEntryId, EarnEvent } from "@billet/contracts-domain/coins";
import { EpochMillis, IdempotencyKey, UserId } from "@billet/contracts-domain/ids";
import { InkId } from "@billet/contracts-domain/inks";
import { PostageId } from "@billet/contracts-domain/postage";
import { ListCommand, SharedList } from "@billet/contracts-domain/list";
import { Mood } from "@billet/contracts-domain/mood";
import { Note } from "@billet/contracts-domain/note";
import { NoteReaction, Reaction } from "@billet/contracts-domain/reaction";
import { PairId } from "@billet/contracts-domain/pair-id";
import { LayoutChange } from "@billet/contracts-domain/decor";
import { CollectionId, RoomItemId, ShopOffer } from "@billet/contracts-domain/shop";
import { PriceTerms } from "@billet/contracts-domain/shop-catalog";
import { PresenceState } from "@billet/contracts-realtime/client-message";
import { PlayPass } from "./play.ts";
import { RiddleReward, RiddleWrite } from "./riddle-rules.ts";

/** Who claimed the invite, and when. */
export const RoomJoin = Schema.Struct({ user: UserId, at: EpochMillis });
export type RoomJoin = typeof RoomJoin.Type;

/** Everything that can change a room. Ids and times are settled before a command reaches `decide`. */
export const RoomCommand = Schema.TaggedUnion({
  /** `joined` is who claimed the invite, and when: present when pairing opens the room. */
  Open: {
    pairId: PairId,
    members: Schema.Tuple([UserId, UserId]),
    joined: Schema.optionalKey(RoomJoin),
    /** Both members had welcome coins in an earlier room, so this one opens without them. */
    welcomed: Schema.optionalKey(Schema.Boolean),
  },
  SendNote: { note: Note, key: IdempotencyKey },
  SetPresence: { user: UserId, state: PresenceState },
  /** Sets `by`'s reaction to `note`, or takes it back when `reaction` is absent. */
  React: {
    by: UserId,
    note: Note,
    current: Schema.optionalKey(NoteReaction),
    reaction: Schema.optionalKey(Reaction),
    at: EpochMillis,
  },
  /** Adopts the cat, or renames it. `natureSeed` and `at` are used only by an adoption. */
  SaveCat: {
    user: UserId,
    name: CatName,
    pronouns: Schema.optionalKey(CatPronouns),
    look: CatLook,
    utcOffsetSeconds: UtcOffsetSeconds,
    natureSeed: NatureSeed,
    at: EpochMillis,
  },
  RecordCatEvent: { id: IdempotencyKey, by: UserId, at: EpochMillis, event: CatEvent },
  /** Gives the pair ink colours, as the wallet does once it has taken their coins. */
  GrantInks: { inks: Schema.Array(InkId) },
  /** Gives the pair room pieces it does not have, as a kept purchase comes back after a pairing. */
  GrantItems: { items: Schema.Array(RoomItemId) },
  /** Gives the pair stamps and seals it does not have, as a kept purchase comes back. */
  GrantPostage: { postage: Schema.Array(PostageId) },
  /** Buys one ink with the pair's coins, at its catalog price. `id` is the buyer's, once. */
  Buy: {
    id: IdempotencyKey,
    by: UserId,
    ink: InkId,
    at: EpochMillis,
    terms: Schema.optionalKey(PriceTerms),
  },
  /**
   * Buys an offer with coins; a deal is priced on the pair's local day. `id` is the buyer's, once.
   */
  Order: {
    id: IdempotencyKey,
    by: UserId,
    offer: ShopOffer,
    at: EpochMillis,
    utcOffsetSeconds: Schema.optionalKey(UtcOffsetSeconds),
    terms: Schema.optionalKey(PriceTerms),
    /** The buyer's pass, for a Plus appliance; `metered` refuses it. Absent, nothing is locked. */
    pass: Schema.optionalKey(PlayPass),
  },
  /**
   * Stands a piece in the room, moves it, or takes it back to the closet. `id` is applied once, in the
   * order commands arrive.
   */
  ChangeLayout: { by: UserId, id: IdempotencyKey, change: LayoutChange },
  /** `offered`: the catalog sells `item`, though the canonical list does not. */
  SetWish: {
    by: UserId,
    item: RoomItemId,
    wished: Schema.Boolean,
    offered: Schema.optionalKey(Schema.Boolean),
  },
  /** Gives the pair its welcome coins, once: the room service sends it after an open. */
  Welcome: { at: EpochMillis },
  /** Opens the pair's free gift of the local day, once a day for the pair. */
  OpenGift: { by: UserId, at: EpochMillis, utcOffsetSeconds: UtcOffsetSeconds },
  /** Collects a collection's bonus, once ever, when the pair owns every piece. */
  ClaimBonus: { by: UserId, at: EpochMillis, collection: CollectionId },
  /** Pays something the couple did in the app, within its daily cap and once per ref. */
  Earn: { by: UserId, at: EpochMillis, utcOffsetSeconds: UtcOffsetSeconds, event: EarnEvent },
  /**
   * Counts the local day `happenedAt` falls on, held within the day before `at`, the room's clock.
   */
  RecordStreakDay: {
    by: UserId,
    at: EpochMillis,
    happenedAt: EpochMillis,
    utcOffsetSeconds: UtcOffsetSeconds,
  },
  /** Brings back the pair's streak after one missed day, on `by`'s local day. */
  RestoreStreak: { by: UserId, at: EpochMillis, utcOffsetSeconds: UtcOffsetSeconds },
  /** Replaces `by`'s check-in. `note` is as the caller sent it: the room trims and bounds it. */
  SetMood: { by: UserId, mood: Mood, note: Schema.optionalKey(Schema.String), at: EpochMillis },
  /**
   * `list` is the stored list it names, if any; `paid` is whether its item already earned a tick.
   */
  ChangeList: {
    by: UserId,
    at: EpochMillis,
    utcOffsetSeconds: UtcOffsetSeconds,
    change: ListCommand,
    list: Schema.optionalKey(SharedList),
    paid: Schema.Boolean,
  },
  /**
   * One draw-guess change; `reward`, set when it ends the round, is journaled as `GamePlayed`.
   */
  SaveRiddle: {
    by: UserId,
    at: EpochMillis,
    write: RiddleWrite,
    reward: Schema.optionalKey(RiddleReward),
  },
  /** Coins bought with money; `id` is the payments ledger's entry id, written once. */
  CreditPurchase: {
    id: CoinEntryId,
    kind: Schema.Literals(["purchase", "refund"]),
    coins: Schema.Int.check(Schema.isGreaterThanOrEqualTo(0)),
    ref: Schema.String.check(Schema.isNonEmpty(), Schema.isMaxLength(100)),
    at: EpochMillis,
  },
});
export type RoomCommand = typeof RoomCommand.Type;
