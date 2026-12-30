import { Effect, Layer, Schema } from "effect";
import { NotesUnavailable } from "@billet/backend-notes/notes-error";
import { PairRooms } from "@billet/backend-notes/pair-rooms";
import { InkId } from "@billet/contracts-domain/inks";
import { GiftsResult } from "@billet/backend-pair-room/gifts";
import { ListsResult } from "@billet/backend-pair-room/lists";
import { PickTonightResult } from "@billet/backend-pair-room/pick-tonight";
import { GuessResult } from "@billet/backend-pair-room/guess";
import { RiddleResult } from "@billet/backend-pair-room/riddle";
import { SchoolResult } from "@billet/backend-pair-room/school";
import { StoryResult } from "@billet/backend-pair-room/story";
import { PairGamesResult } from "@billet/backend-pair-room/pair-games";
import { PlayResult } from "@billet/backend-pair-room/play";
import { RoomDecision } from "@billet/backend-pair-room/room-decision";
import { SequencedNote } from "@billet/backend-pair-room/room-state";
import { CatEntry } from "@billet/contracts-domain/cat";
import { CatNudgesSaved } from "@billet/backend-pair-room/cat-nudge";
import { ActivityResponse } from "@billet/contracts-http-api/activity";
import { CatResponse } from "@billet/contracts-http-api/cat";
import { CoinsResponse } from "@billet/contracts-http-api/coins";
import { ShopResponse } from "@billet/contracts-http-api/shop";
import { NoteReaction } from "@billet/contracts-domain/reaction";
import { MoodCheckIn } from "@billet/contracts-domain/mood";
import { LoveStreak } from "@billet/contracts-domain/streak";
import type { PairRoom } from "./pair-room-durable-object.ts";
import { spanMethods } from "@billet/backend-observability/span-methods";

const decodeDecision = Schema.decodeUnknownEffect(RoomDecision);
const decodeNotes = Schema.decodeUnknownEffect(Schema.Array(SequencedNote));
const decodeCat = Schema.decodeUnknownEffect(Schema.NullOr(CatResponse));
const decodeReactions = Schema.decodeUnknownEffect(Schema.Array(NoteReaction));
const decodeJournal = Schema.decodeUnknownEffect(Schema.Array(CatEntry));
const decodeNudgesSaved = Schema.decodeUnknownEffect(CatNudgesSaved);
const decodeActivity = Schema.decodeUnknownEffect(ActivityResponse);
const decodeUnread = Schema.decodeUnknownEffect(Schema.Int);
const decodeInks = Schema.decodeUnknownEffect(Schema.Array(InkId));
const decodeCoins = Schema.decodeUnknownEffect(Schema.NullOr(CoinsResponse));
const decodeShop = Schema.decodeUnknownEffect(Schema.NullOr(ShopResponse));
const decodeMoods = Schema.decodeUnknownEffect(Schema.Array(MoodCheckIn));
const decodeStreak = Schema.decodeUnknownEffect(Schema.NullOr(LoveStreak));
const decodeGifts = Schema.decodeUnknownEffect(GiftsResult);
const decodeLists = Schema.decodeUnknownEffect(ListsResult);
const decodePickTonight = Schema.decodeUnknownEffect(PickTonightResult);
const decodeSchool = Schema.decodeUnknownEffect(SchoolResult);
const decodeStory = Schema.decodeUnknownEffect(StoryResult);
const decodePairGames = Schema.decodeUnknownEffect(PairGamesResult);
const decodePlay = Schema.decodeUnknownEffect(PlayResult);
const decodeGuess = Schema.decodeUnknownEffect(GuessResult);
const decodeRiddle = Schema.decodeUnknownEffect(RiddleResult);

const unavailable = (cause: unknown) => new NotesUnavailable({ reason: "room-unavailable", cause });

/** RPC erases tuples and brands from the stub's types, so a reply is decoded as it comes back. */
const callRoom = <A, E>(
  call: () => Promise<unknown>,
  decode: (reply: unknown) => Effect.Effect<A, E>,
) =>
  Effect.tryPromise({ try: call, catch: unavailable }).pipe(
    Effect.flatMap(decode),
    Effect.mapError(unavailable),
  );

/** A couple's object is named after its pair id. */
export const PairRoomsLive = (rooms: DurableObjectNamespace<PairRoom>): Layer.Layer<PairRooms> =>
  Layer.succeed(
    PairRooms,
    PairRooms.of(
      spanMethods("PairRooms", {
        open: (pairId, members, joined, welcomed) =>
          callRoom(
            () => rooms.getByName(pairId).open(pairId, members, joined, welcomed),
            decodeDecision,
          ),
        sendNote: (pairId, author, request) =>
          callRoom(() => rooms.getByName(pairId).sendNote(author, request), decodeDecision),
        inks: (pairId) => callRoom(() => rooms.getByName(pairId).inks(), decodeInks),
        grantItems: (pairId, items) =>
          callRoom(() => rooms.getByName(pairId).grantItems(items), decodeDecision),
        grantPostage: (pairId, postage) =>
          callRoom(() => rooms.getByName(pairId).grantPostage(postage), decodeDecision),
        grantInks: (pairId, inks) =>
          callRoom(() => rooms.getByName(pairId).grantInks(inks), decodeDecision),
        coins: (pairId, after, limit) =>
          callRoom(() => rooms.getByName(pairId).coins(after, limit), decodeCoins),
        buy: (pairId, by, id, ink, terms) =>
          callRoom(() => rooms.getByName(pairId).buy(by, id, ink, terms), decodeDecision),
        shop: (pairId) => callRoom(() => rooms.getByName(pairId).shop(), decodeShop),
        order: (pairId, by, id, offer, utcOffsetSeconds, terms, pass) =>
          callRoom(
            () => rooms.getByName(pairId).order(by, id, offer, utcOffsetSeconds, terms, pass),
            decodeDecision,
          ),
        openGift: (pairId, by, utcOffsetSeconds) =>
          callRoom(() => rooms.getByName(pairId).openGift(by, utcOffsetSeconds), decodeDecision),
        claimBonus: (pairId, by, collection) =>
          callRoom(() => rooms.getByName(pairId).claimBonus(by, collection), decodeDecision),
        earn: (pairId, by, event, utcOffsetSeconds) =>
          callRoom(() => rooms.getByName(pairId).earn(by, event, utcOffsetSeconds), decodeDecision),
        creditPurchase: (pairId, credit) =>
          callRoom(() => rooms.getByName(pairId).creditPurchase(credit), decodeDecision),
        changeLayout: (pairId, by, id, change) =>
          callRoom(() => rooms.getByName(pairId).changeLayout(by, id, change), decodeDecision),
        setWish: (pairId, by, item, wished, offered) =>
          callRoom(
            () => rooms.getByName(pairId).setWish(by, item, wished, offered),
            decodeDecision,
          ),
        notesAfter: (pairId, afterSeq, limit) =>
          callRoom(() => rooms.getByName(pairId).notes(afterSeq, limit), decodeNotes),
        forgetMember: (pairId, user) =>
          callRoom(() => rooms.getByName(pairId).forgetMember(user), decodeNotes),
        destroy: (pairId) =>
          callRoom(
            () => rooms.getByName(pairId).destroy(),
            () => Effect.void,
          ),
        endSessions: (pairId) =>
          callRoom(
            () => rooms.getByName(pairId).endSessions(),
            () => Effect.void,
          ),
        saveCat: (pairId, user, request, natureSeed) =>
          callRoom(
            () => rooms.getByName(pairId).saveCat(user, request, natureSeed),
            decodeDecision,
          ),
        recordCatEvent: (pairId, user, request) =>
          callRoom(() => rooms.getByName(pairId).recordCatEvent(user, request), decodeDecision),
        cat: (pairId) => callRoom(() => rooms.getByName(pairId).cat(), decodeCat),
        catJournal: (pairId, afterSeq, limit) =>
          callRoom(() => rooms.getByName(pairId).catJournal(afterSeq, limit), decodeJournal),
        setCatNudges: (pairId, user, on) =>
          callRoom(() => rooms.getByName(pairId).setCatNudges(user, on), decodeNudgesSaved),
        activity: (pairId, caller, before, limit) =>
          callRoom(() => rooms.getByName(pairId).activity(caller, before, limit), decodeActivity),
        react: (pairId, by, request) =>
          callRoom(() => rooms.getByName(pairId).react(by, request), decodeDecision),
        reactions: (pairId, afterRev, limit) =>
          callRoom(() => rooms.getByName(pairId).reactions(afterRev, limit), decodeReactions),
        setMood: (pairId, by, request) =>
          callRoom(() => rooms.getByName(pairId).setMood(by, request), decodeDecision),
        moods: (pairId) => callRoom(() => rooms.getByName(pairId).moods(), decodeMoods),
        recordStreakDay: (pairId, by, request) =>
          callRoom(() => rooms.getByName(pairId).recordStreakDay(by, request), decodeDecision),
        restoreStreak: (pairId, by, request) =>
          callRoom(() => rooms.getByName(pairId).restoreStreak(by, request), decodeDecision),
        streak: (pairId) => callRoom(() => rooms.getByName(pairId).streak(), decodeStreak),
        gifts: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).gifts(by, command), decodeGifts),
        pickTonight: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).pickTonight(by, command), decodePickTonight),
        riddle: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).riddle(by, command), decodeRiddle),
        guess: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).guess(by, command), decodeGuess),
        school: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).school(by, command), decodeSchool),
        story: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).story(by, command), decodeStory),
        pairGames: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).pairGames(by, command), decodePairGames),
        play: (pairId, by, command) =>
          callRoom(() => rooms.getByName(pairId).play(by, command), decodePlay),
        lists: (pairId, by, request) =>
          callRoom(() => rooms.getByName(pairId).lists(by, request), decodeLists),
        markActivityRead: (pairId, user, upTo) =>
          callRoom(() => rooms.getByName(pairId).markActivityRead(user, upTo), decodeUnread),
      }),
    ),
  );
