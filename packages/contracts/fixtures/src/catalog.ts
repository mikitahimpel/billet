import { Schema } from "effect";
import {
  ActivityCursor,
  ActivityEvent,
  ActivityItem,
  ActivityTarget,
} from "@billet/contracts-domain/activity";
import {
  CatEntry,
  CatEvent,
  CatNeeds,
  CatProfile,
  CatTemper,
  drawGuessGame,
} from "@billet/contracts-domain/cat";
import { DateIdea } from "@billet/contracts-domain/date-ideas";
import { DeliveryLane } from "@billet/contracts-domain/delivery-lane";
import {
  DeviceId,
  IdempotencyKey,
  InviteCode,
  MediaKey,
  NoteId,
  ReviewCode,
  UserId,
} from "@billet/contracts-domain/ids";
import { ExperimentKey, VariantId } from "@billet/contracts-domain/flags";
import { CompactStrokes, Stroke } from "@billet/contracts-domain/ink";
import { freeInk, Ink, InkId, inkOf, inks } from "@billet/contracts-domain/inks";
import { Note } from "@billet/contracts-domain/note";
import { PairId } from "@billet/contracts-domain/pair-id";
import { ParcelId, ParcelOffer } from "@billet/contracts-domain/plus";
import {
  MockPlusRequest,
  OpenParcelRequest,
  OpenParcelResponse,
  PlusResponse,
  PlusState,
  SubscribeRequest,
} from "@billet/contracts-http-api/plus";
import { PushToken } from "@billet/contracts-domain/push-token";
import { AccountResponse, DeleteAccountRequest } from "@billet/contracts-http-api/account";
import { ApiError } from "@billet/contracts-http-api/api-error";
import { BlockedResponse, ReportPartnerRequest } from "@billet/contracts-http-api/safety";
import {
  AccountKey,
  AuthChallengeResponse,
  AuthNonce,
  IdentityToken,
  SessionResponse,
  SessionToken,
  SignInAnonymouslyRequest,
  SignInWithAppleRequest,
} from "@billet/contracts-http-api/auth";
import { ShopCatalogItem } from "@billet/contracts-domain/shop-catalog";
import { DateCatalogResponse } from "@billet/contracts-http-api/dates";
import { RegisterPushTokenRequest } from "@billet/contracts-http-api/device";
import { ReportEventsRequest } from "@billet/contracts-http-api/events";
import { InstallReport } from "@billet/contracts-http-api/installs";
import { FlagsResponse } from "@billet/contracts-http-api/flags";
import {
  BuyRequest,
  BuyResponse,
  CoinsResponse,
  EarnRequest,
  EarnResponse,
} from "@billet/contracts-http-api/coins";
import { InksResponse } from "@billet/contracts-http-api/inks";
import {
  DemoPartnerResponse,
  DisplayName,
  PairResponse,
  SetDisplayNameRequest,
  SetTogetherSinceRequest,
} from "@billet/contracts-http-api/pair";
import {
  ClaimBonusRequest,
  ClaimBonusResponse,
  OpenGiftRequest,
  OpenGiftResponse,
  OrderRequest,
  OrderResponse,
  ShopCatalogResponse,
  ShopResponse,
  WishRequest,
} from "@billet/contracts-http-api/shop";
import {
  CollectionId,
  GiftReward,
  PieceSetId,
  RoomItemId,
  ShopOffer,
} from "@billet/contracts-domain/shop";
import { CoinEntry, EarnEvent, EarnRef, LocalDay } from "@billet/contracts-domain/coins";
import {
  type AppStatus,
  MaintenanceResponse,
  StatusResponse,
} from "@billet/contracts-http-api/status";
import {
  ClaimInviteRequest,
  ClaimInviteResponse,
  ClaimReviewCodeRequest,
  CreateInviteResponse,
} from "@billet/contracts-http-api/invite";
import {
  AppStoreNotificationRequest,
  MockPurchaseRequest,
  PurchaseRequest,
  PurchaseResponse,
  PurchasesResponse,
} from "@billet/contracts-http-api/purchase";
import {
  ListNotesResponse,
  SendNoteRequest,
  SendNoteResponse,
  UploadImageResponse,
} from "@billet/contracts-http-api/note";
import {
  OnboardingResponse,
  SaveOnboardingAnswerRequest,
} from "@billet/contracts-http-api/onboarding";
import { OnboardingAnswer, OnboardingStep } from "@billet/contracts-domain/onboarding";
import {
  CatJournalResponse,
  CatResponse,
  RecordCatEventRequest,
  RecordCatEventResponse,
  SaveCatRequest,
  SetCatNudgesRequest,
} from "@billet/contracts-http-api/cat";
import {
  ActivityResponse,
  ActivityUnreadResponse,
  MarkActivityReadRequest,
} from "@billet/contracts-http-api/activity";
import { ClientMessage } from "@billet/contracts-realtime/client-message";
import { ServerMessage } from "@billet/contracts-realtime/server-message";
import { PushPayload } from "@billet/contracts-push/push-payload";
import { NoteReaction } from "@billet/contracts-domain/reaction";
import { MoodCheckIn } from "@billet/contracts-domain/mood";
import { SetMoodRequest } from "@billet/contracts-http-api/mood";
import { LoveStreak } from "@billet/contracts-domain/streak";
import {
  RecordStreakDayRequest,
  RestoreStreakRequest,
  StreakResponse,
} from "@billet/contracts-http-api/streak";
import { WeeklyRecapResponse } from "@billet/contracts-http-api/recap";
import {
  ListReactionsResponse,
  ReactRequest,
  ReactResponse,
} from "@billet/contracts-http-api/reaction";
import {
  DeleteGiftWishRequest,
  GiftsResponse,
  GiftWish,
  MarkGiftReceivedRequest,
  SaveGiftWishRequest,
  SaveLovesRequest,
  SetGiftPlanRequest,
} from "@billet/contracts-http-api/gifts";

import { ListCommand, SharedList } from "@billet/contracts-domain/list";
import { ChangeListRequest, ListsResponse } from "@billet/contracts-http-api/lists";
import { TitleDetails, TitleSearchResponse } from "@billet/contracts-http-api/titles";
import { PickMatch, PickTitle } from "@billet/contracts-domain/pick-tonight";
import { PickSwipeRequest, PickTonightResponse } from "@billet/contracts-http-api/pick-tonight";
import { LessonRequest, RoutineRequest, SchoolResponse } from "@billet/contracts-http-api/school";
import { StoryMarkRequest, StoryResponse } from "@billet/contracts-http-api/story";
import { PairGameMoveRequest, PairGamesResponse } from "@billet/contracts-http-api/pair-games";
import { PlayResponse } from "@billet/contracts-http-api/play";
import {
  PairGameMove,
  PairGameMoveId,
  PairGameRound,
  PairGameRoundId,
} from "@billet/contracts-domain/pair-game";
import { TrickId } from "@billet/contracts-domain/school";
import { StoryId, StoryMark } from "@billet/contracts-domain/story";
import {
  GuessQuestion,
  GuessQuestionId,
  GuessReveal,
  GuessScore,
} from "@billet/contracts-domain/guess";
import { Riddle } from "@billet/contracts-domain/riddle";
import {
  GuessRiddleRequest,
  GuessRiddleResponse,
  RiddlesResponse,
  SendRiddleRequest,
} from "@billet/contracts-http-api/riddle";
import {
  GuessAnswerRequest,
  GuessCatalogResponse,
  GuessResponse,
} from "@billet/contracts-http-api/guess";

export interface Fixture {
  /** Swift type name and golden directory name. */
  readonly name: string;
  readonly schema: Schema.Codec<unknown, unknown>;
  readonly samples: Readonly<Record<string, unknown>>;
  /** For tagged unions: the `_tag`s that must each have a sample. */
  readonly tags?: ReadonlyArray<string>;
}

const fixture = <S extends Schema.Codec<unknown, unknown>>(
  name: string,
  schema: S,
  samples: Record<string, S["Type"]>,
): Fixture => {
  const cases = (schema as { cases?: Record<string, unknown> }).cases;
  return cases === undefined
    ? { name, schema, samples }
    : { name, schema, samples, tags: Object.keys(cases) };
};

const alice = Schema.decodeUnknownSync(UserId)("user-alice");
const bob = Schema.decodeUnknownSync(UserId)("user-bob");
const noteId = Schema.decodeUnknownSync(NoteId)("note-1");
const image = Schema.decodeUnknownSync(MediaKey)("pairs/pair-1/notes/note-1.png");
const pairId = Schema.decodeUnknownSync(PairId)("pair-1");
const code = Schema.decodeUnknownSync(InviteCode)("ABCD2345EF");
const reviewCode = Schema.decodeUnknownSync(ReviewCode)("ABCD2345EFGHJKLMNPQRSTUVWX");
const experimentKey = Schema.decodeUnknownSync(ExperimentKey)("home-direction");
const otherExperimentKey = Schema.decodeUnknownSync(ExperimentKey)("invite-card");
const variantId = Schema.decodeUnknownSync(VariantId)("window-seat");
const trickId = Schema.decodeUnknownSync(TrickId);
const routineSteps = [
  { trick: trickId("sit"), landed: true },
  { trick: trickId("spin"), landed: false },
  { trick: trickId("high-five"), landed: true },
];
const storyId = Schema.decodeUnknownSync(StoryId);
const gameMoveId = Schema.decodeUnknownSync(PairGameMoveId);
const sudokuRound = Schema.decodeUnknownSync(PairGameRoundId)("s-e-3f2a9c01d4b7e6a0");
const shelfRound = Schema.decodeUnknownSync(PairGameRoundId)("w-2-9c01d4b7e6a03f2a");
const checkersRound = Schema.decodeUnknownSync(PairGameRoundId)("c-00000000000000ab");
const sudokuStart: PairGameMove = {
  id: gameMoveId("a1b2c3d4-0001"),
  n: 1,
  by: alice,
  kind: "start",
  args: [],
  at: 1_700_000_400_000,
};
const sudokuSet: PairGameMove = {
  id: gameMoveId("b5e6f7a8-0002"),
  n: 2,
  by: bob,
  kind: "set",
  args: [40, 7],
  at: 1_700_000_405_000,
};
const shelfPlace: PairGameMove = {
  id: gameMoveId("a1b2c3d4-0003"),
  n: 2,
  by: alice,
  kind: "place",
  args: [3, 0, -1, 2],
  at: 1_700_000_410_000,
};
const storyEpisode = storyId("fish-plush");
const otherVariantId = Schema.decodeUnknownSync(VariantId)("control");
const idempotencyKey = Schema.decodeUnknownSync(IdempotencyKey)(
  "6f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f",
);

const deviceId = Schema.decodeUnknownSync(DeviceId)("device-1");
// Sample shapes only: none of these was ever a real credential.
const nonce = Schema.decodeUnknownSync(AuthNonce)("nonce-sample-".padEnd(43, "0"));
const sessionToken = Schema.decodeUnknownSync(SessionToken)("session-sample-".padEnd(43, "0"));
const accountKey = Schema.decodeUnknownSync(AccountKey)("account-key-sample-".padEnd(43, "0"));
const identityToken = Schema.decodeUnknownSync(IdentityToken)("header.payload.signature");
const pushToken = Schema.decodeUnknownSync(PushToken)("ab".repeat(32));

const stroke: Stroke = Stroke.make({
  color: "#B8485F",
  width: 4.5,
  points: [
    { x: 0.25, y: 0.5 },
    { x: 0.75, y: 1.5 },
  ],
});
const compact: CompactStrokes = CompactStrokes.make({
  version: 1,
  strokes: [{ color: "#2A1A1C", width: 3, points: [10, 20, 30, 40] }],
});

const drawing = Note.cases.Drawing.make({
  id: noteId,
  author: alice,
  sentAt: 1_700_000_000_000,
  compact,
  image,
});
// Stored before photos carried a size and a preview: it must still decode.
const photo = Note.cases.Photo.make({ id: noteId, author: bob, sentAt: 1_700_000_001_000, image });
const photoImage = Schema.decodeUnknownSync(MediaKey)("pairs/pair-1/notes/note-2.jpg");
const photoShape = {
  image: photoImage,
  width: 3024,
  height: 4032,
  preview: "LEHV6nWB2yk8pyo0adR*.7kCMdnj",
} as const;
const photoWithCaption = Note.cases.Photo.make({
  id: noteId,
  author: bob,
  sentAt: 1_700_000_001_000,
  ...photoShape,
  caption: "sunset from the bridge 🌉",
});
const photoWithoutCaption = Note.cases.Photo.make({
  id: noteId,
  author: bob,
  sentAt: 1_700_000_001_000,
  ...photoShape,
});
const drawingOnPaper = Note.cases.Drawing.make({
  id: noteId,
  author: alice,
  sentAt: 1_700_000_000_000,
  compact,
  image,
  paper: "sage",
});
const rose = Schema.decodeSync(InkId)("ink-rose");
const decodeCoinEntry = Schema.decodeUnknownSync(CoinEntry);
const lamp = Schema.decodeSync(RoomItemId)("lamp");
const rug = Schema.decodeSync(RoomItemId)("rug");
const tower = Schema.decodeSync(RoomItemId)("tower");
const yarn = Schema.decodeSync(RoomItemId)("yarn");
const readingNook = Schema.decodeSync(PieceSetId)("reading-nook");
const cozyAutumn = Schema.decodeSync(CollectionId)("cozy-autumn");
const giftDay = Schema.decodeSync(LocalDay)("2026-11-05");
const dayBeforeGift = Schema.decodeSync(LocalDay)("2026-11-04");
const recapWeek = {
  first: Schema.decodeSync(LocalDay)("2026-12-21"),
  last: Schema.decodeSync(LocalDay)("2026-12-27"),
};
const earnRef = Schema.decodeSync(EarnRef);
const earnEntry = decodeCoinEntry({
  id: "earn:6f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f",
  kind: "earn",
  amount: 10,
  ref: "6f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f",
  at: 1762350000000,
});
const spendEntry = decodeCoinEntry({
  id: "spend:0c9a8b7d-6e5f-4a3b-9c2d-1e0f9a8b7c6d",
  kind: "spend",
  amount: -60,
  ref: "ink-rose",
  at: 1762350060000,
});
const purchaseEntry = decodeCoinEntry({
  id: "purchase:2000000812345678",
  kind: "purchase",
  amount: 550,
  ref: "com.ourio.app.coins.550",
  at: 1762350240000,
});
const refundEntry = decodeCoinEntry({
  id: "refund:2000000812345678",
  kind: "refund",
  amount: -550,
  ref: "com.ourio.app.coins.550",
  at: 1762436640000,
});
const adminEntry = decodeCoinEntry({
  id: "admin:support-2026-11-06",
  kind: "admin",
  amount: 100,
  ref: "support",
  at: 1762436700000,
});
const giftEntry = decodeCoinEntry({
  id: "gift:2026-11-05",
  kind: "gift",
  amount: 30,
  ref: "2026-11-05",
  at: 1762350180000,
});
const giftItemEntry = decodeCoinEntry({
  id: "gift:2026-11-05",
  kind: "gift",
  amount: 0,
  ref: "yarn",
  at: 1762350180000,
});
const bonusEntry = decodeCoinEntry({
  id: "bonus:cozy-autumn",
  kind: "bonus",
  amount: 150,
  ref: "cozy-autumn",
  at: 1762350240000,
});
const listEarnEntry = decodeCoinEntry({
  id: "earn:list:item-1",
  kind: "earn",
  amount: 5,
  ref: "item-1",
  at: 1762350300000,
});
const blanketFort: DateIdea = {
  id: 1,
  title: "Blanket fort cinema",
  pitch: "Build a fort, pick a movie, phones stay outside",
  place: "home",
  cost: "free",
  time: "evening",
  season: "any",
  art: { path: "/art/dates/1-3f9a0c2b.webp", color: "#6B4A35" },
};
const catTrick: DateIdea = {
  id: 42,
  title: "Teach {cat} a trick",
  pitch: "Ten minutes of treats and patience, then show your partner",
  place: "apart",
  cost: "$$",
  time: "1h",
  season: "winter",
  art: { path: "/art/dates/42.webp", color: "#a1b2c3" },
};

const cloudArmchair: ShopCatalogItem = {
  id: "armchair",
  kind: "furniture" as ShopCatalogItem["kind"],
  name: "Cloud Armchair",
  blurb: "Big enough for two and a cat who insists.",
  mood: "Rested",
  rarity: "epic",
  price: 320,
  section: "furniture" as ShopCatalogItem["section"],
  sortOrder: 10,
  isNew: true,
  asset: { _tag: "Bundled", id: "armchair" },
};
const sunsetPrint: ShopCatalogItem = {
  id: "sunset-print",
  kind: "decor" as ShopCatalogItem["kind"],
  name: "Sunset Print",
  rarity: "rare",
  price: 120,
  sale: { price: 90, from: 1_700_000_000_000, until: 1_700_086_400_000 },
  deal: { discount: 0.25, order: 8 },
  section: "daily-deals" as ShopCatalogItem["section"],
  sortOrder: 20,
  plus: true,
  asset: { _tag: "Picture", key: "0123456789abcdef.webp" },
  minBuild: 120,
};

const catalogInk = (id: string): Ink => {
  const found = inkOf(id);
  if (found === undefined) throw new Error(`no ink ${id} in the catalog`);
  return found;
};
const text = Note.cases.Text.make({
  id: noteId,
  author: bob,
  sentAt: 1_700_000_002_000,
  text: "miss you already 💛",
  paper: "butter",
  ink: rose,
});
const stampedText = Note.cases.Text.make({
  id: noteId,
  author: bob,
  sentAt: 1_700_000_004_000,
  text: "sealed with love",
  paper: "cream",
  stamp: "moon",
  seal: "rose",
  ink: rose,
});
const sealedDrawing = Note.cases.Drawing.make({
  id: noteId,
  author: alice,
  sentAt: 1_700_000_005_000,
  compact,
  image,
  paper: "sky",
  seal: "night",
});
const plainText = Note.cases.Text.make({
  id: noteId,
  author: alice,
  sentAt: 1_700_000_003_000,
  text: "home soon",
  ink: freeInk,
});

const maintenanceStatus: AppStatus = {
  maintenance: {
    active: true,
    message: { key: "maintenance.default", text: "billet is resting for a little while." },
    until: "2026-11-03T22:30:00Z",
  },
  minVersion: "1.0",
};

const onboardingStep = Schema.decodeUnknownSync(OnboardingStep);
const onboardingTitle = (en: string, ru: string) => ({ en, ru });
const ageStep = onboardingStep({
  _tag: "Single",
  id: "age",
  title: onboardingTitle("How old are you?", "Сколько тебе лет?"),
  subtitle: onboardingTitle("Only you see this.", "Это видишь только ты."),
  skippable: true,
  options: [
    { id: "age-18-24", label: onboardingTitle("18–24", "18–24") },
    { id: "age-45-plus", label: onboardingTitle("45+", "45+") },
  ],
});
const goalsStep = onboardingStep({
  _tag: "Multi",
  id: "goals",
  title: onboardingTitle("What do you want to do together?", "Что вы хотите делать вместе?"),
  skippable: true,
  options: [
    { id: "widgets", label: onboardingTitle("Use widgets", "Пользоваться виджетами"), emoji: "📱" },
    {
      id: "just-exploring",
      label: onboardingTitle("Just exploring", "Просто смотрю"),
      exclusive: true,
    },
  ],
});
const rangeStep = onboardingStep({
  _tag: "Range",
  id: "notes-a-day",
  title: onboardingTitle("How many notes a day?", "Сколько записок в день?"),
  skippable: true,
  min: 0,
  max: 10,
  step: 1,
  unit: onboardingTitle("notes", "записок"),
});
const nameStep = onboardingStep({
  _tag: "Text",
  id: "name",
  title: onboardingTitle("What does your person call you?", "Как тебя называет твой человек?"),
  skippable: true,
  placeholder: onboardingTitle("Your name", "Имя"),
  maxLength: 20,
});
const onboardingAnswer = Schema.decodeUnknownSync(OnboardingAnswer);

const catProfile = Schema.decodeUnknownSync(CatProfile)({
  name: "Mochi",
  look: { model: "marmalade", coat: "natural" },
  bornAt: 1_700_000_000_000,
  natureSeed: "12345678901234567890",
  utcOffsetSeconds: 3600,
});
const catEvents = {
  fed: { _tag: "Fed", grams: 40 },
  petted: { _tag: "Petted" },
  played: { _tag: "Played" },
  watered: { _tag: "Watered" },
  "note-shared": { _tag: "NoteShared", note: "note-1", kind: "Photo" },
  "game-played": { _tag: "GamePlayed", game: "laser", score: 7, won: true },
  slept: { _tag: "Slept" },
  shooed: { _tag: "Shooed" },
  "mouse-hidden": { _tag: "MouseHidden", spot: "windowSeat", line: "under the rug, obviously" },
  "mouse-hidden-no-line": { _tag: "MouseHidden", spot: "basket" },
  "mouse-found": {
    _tag: "MouseFound",
    hidden: "00000000-0000-4000-8000-000000000009",
    spot: "windowSeat",
    tries: 3,
    seconds: 74,
  },
} as const;
const catEvent = (name: keyof typeof catEvents): CatEvent =>
  Schema.decodeUnknownSync(CatEvent)(catEvents[name]);
const catEntry = (seq: number, name: keyof typeof catEvents, by = alice): CatEntry =>
  Schema.decodeUnknownSync(CatEntry)({
    seq,
    id: idempotencyKey,
    by,
    at: 1_700_000_100_000 + seq * 1000,
    event: catEvents[name],
  });
const catTemper: CatTemper = { curious: 0.5, lazy: 0.46, cuddly: 0.62 };
const catNeeds: CatNeeds = {
  at: 1_700_000_200_000,
  full: 0.81,
  rested: 0.64,
  loved: 0.52,
  playful: 0.43,
  mood: 0.57,
  asleep: false,
};
const lonelyCatNeeds: CatNeeds = { ...catNeeds, loved: 0.31, missing: bob };

const heart: NoteReaction = {
  rev: 3,
  note: noteId,
  by: alice,
  at: 1_700_000_002_000,
  reaction: "heart",
};
const takenBack: NoteReaction = { rev: 4, note: noteId, by: alice, at: 1_700_000_003_000 };

const sleepy: MoodCheckIn = { user: bob, mood: "sleepy", at: 1_700_000_004_000 };
const missingAlice: MoodCheckIn = {
  user: alice,
  mood: "missing",
  note: "come home soon 🌙",
  at: 1_700_000_005_000,
};

const activityEvents = {
  "cat-fed": { _tag: "CatFed", grams: 40 },
  "cat-petted": { _tag: "CatPetted" },
  "cat-played": { _tag: "CatPlayed" },
  "cat-game-played": { _tag: "CatGamePlayed", game: "laser", score: 7, won: true },
  "cat-slept": { _tag: "CatSlept" },
  "cat-shooed": { _tag: "CatShooed" },
  "mouse-hidden": { _tag: "MouseHidden", spot: "windowSeat" },
  "mouse-found": { _tag: "MouseFound", spot: "windowSeat", tries: 3, seconds: 74 },
  "plant-watered": { _tag: "PlantWatered", plant: "monstera" },
  "plant-watered-by-the-window": { _tag: "PlantWatered" },
  "cat-adopted": { _tag: "CatAdopted", name: "Mochi" },
  "cat-renamed": { _tag: "CatRenamed", name: "Мочи 🐾" },
  "partner-joined": { _tag: "PartnerJoined" },
  "note-sent": { _tag: "NoteSent", note: "note-1", kind: "Drawing" },
  reacted: { _tag: "Reacted", note: "note-1", reaction: "heart" },
  "mood-shared": { _tag: "MoodShared", mood: "sleepy" },
  purchased: {
    _tag: "Purchased",
    offer: "bundle:starter-ink",
    items: ["ink-rose", "armchair"],
    coins: 120,
  },
  "purchased-one": { _tag: "Purchased", items: ["armchair"], coins: 80 },
  "gift-claimed": { _tag: "GiftClaimed", coins: 10 },
  "bonus-earned": { _tag: "BonusEarned", collection: "cozy-cabin", coins: 50 },
  "coins-bought": {
    _tag: "CoinsBought",
    productId: "com.ourio.app.coins.small",
    coins: 500,
  },
  refunded: { _tag: "Refunded", productId: "com.ourio.app.coins.small", coins: 500 },
  "streak-reached": { _tag: "StreakReached", days: 7 },
  "list-item-added": {
    _tag: "ListItemAdded",
    list: "00000000-0000-4000-8000-0000000000c1",
    kind: "groceries",
    title: "Groceries",
    count: 3,
    text: "Oat milk",
  },
} as const;
const activityTargets = {
  note: { _tag: "Note", note: "note-1" },
  moments: { _tag: "Moments", note: "note-1" },
  cat: { _tag: "Cat" },
  plant: { _tag: "Plant", plant: "monstera" },
  "shop-item": { _tag: "ShopItem", id: "armchair" },
  "shop-offer": { _tag: "ShopOffer", id: "deal:2026-11-05:0" },
  list: { _tag: "List", list: "00000000-0000-4000-8000-0000000000c1" },
} as const;
const decodeSamples = <S extends Schema.Codec<unknown, unknown>>(
  schema: S,
  samples: Readonly<Record<string, unknown>>,
): Record<string, S["Type"]> =>
  Object.fromEntries(
    Object.entries(samples).map(([name, sample]) => [
      name,
      Schema.decodeUnknownSync(schema)(sample),
    ]),
  );
const decodeActivityItem = Schema.decodeUnknownSync(ActivityItem);
/** The server's cursor for an item: its time, zero-padded, then its id. */
const activityItem = (item: {
  readonly id: string;
  readonly at: number;
  readonly [key: string]: unknown;
}) => decodeActivityItem({ ...item, cursor: `${String(item.at).padStart(16, "0")}~${item.id}` });
const fedItem = activityItem({
  id: `cat:${idempotencyKey}`,
  at: 1_700_000_101_000,
  actor: "Partner",
  event: activityEvents["cat-fed"],
  target: activityTargets.cat,
});
const drawingItem = activityItem({
  id: "note:note-1",
  at: 1_700_000_100_000,
  actor: "Me",
  event: activityEvents["note-sent"],
  target: activityTargets.moments,
});
const refundItem = activityItem({
  id: "refund:2000000123456789",
  at: 1_700_000_099_000,
  actor: "Store",
  event: activityEvents.refunded,
});
const activityCursor = Schema.decodeUnknownSync(ActivityCursor)(`0001700000100000~note:note-1`);

const braceletWish: GiftWish = {
  id: idempotencyKey,
  owner: alice,
  title: "Silver charm bracelet",
  link: "https://example.com/bracelet",
  price: "$65",
  note: "the one with the little moon",
  mostWanted: true,
  occasion: { title: "Alice's birthday", date: 1_700_600_000_000 },
  addedAt: 1_700_000_000_000,
};

const sunflowers: GiftWish = {
  id: Schema.decodeUnknownSync(IdempotencyKey)("00000000-0000-4000-8000-0000000000b2"),
  owner: alice,
  title: "Sunflowers",
  link: "",
  price: "",
  note: "",
  mostWanted: false,
  addedAt: 1_700_000_000_000,
  receivedAt: 1_700_086_400_000,
  giftedBy: bob,
};

const aliceLoves = {
  sizes: "S, shoes 38",
  flowers: "Peonies",
  coffee: "Iced oat latte",
  sweets: "",
  allergies: "",
  avoid: "Lilies",
};

const listKey = "00000000-0000-4000-8000-0000000000d1";
const groceriesId = "00000000-0000-4000-8000-0000000000c1";
const milkId = "00000000-0000-4000-8000-0000000000c2";
const groceries = Schema.decodeUnknownSync(SharedList)({
  id: groceriesId,
  kind: "groceries",
  title: "Groceries",
  icon: { symbol: "basket.fill", tint: "sage" },
  items: [
    {
      id: milkId,
      text: "Oat milk",
      author: alice,
      addedAt: 1_700_000_000_000,
      doneBy: bob,
      doneAt: 1_700_000_600_000,
      quantity: "2",
      note: "the barista one",
      icon: "milk",
      aisle: "dairy",
      wants: [],
    },
    {
      id: "00000000-0000-4000-8000-0000000000c3",
      text: "Pears",
      author: bob,
      addedAt: 1_700_000_100_000,
      wants: [alice],
    },
  ],
});
const toWatch = Schema.decodeUnknownSync(SharedList)({
  id: "00000000-0000-4000-8000-0000000000c4",
  kind: "watch",
  title: "To watch",
  icon: { symbol: "popcorn.fill", tint: "coral" },
  items: [
    {
      id: "00000000-0000-4000-8000-0000000000c5",
      text: "Past Lives",
      author: alice,
      addedAt: 1_700_000_200_000,
      media: {
        kind: "movie",
        tmdb: 666277,
        year: 2023,
        posterPath: "/gmTocN1iLLDyjEJir2CBnt2EhGE.jpg",
      },
      wants: [alice, bob],
    },
  ],
});
const pickItem = Schema.decodeUnknownSync(PickTitle)({
  _tag: "Item",
  item: "00000000-0000-4000-8000-0000000000c5",
});
const pickArrival = Schema.decodeUnknownSync(PickTitle)({
  _tag: "Title",
  kind: "movie",
  tmdb: 329865,
});
const pickMatch = Schema.decodeUnknownSync(PickMatch)({
  title: pickItem,
  name: "Past Lives",
  posterPath: "/gmTocN1iLLDyjEJir2CBnt2EhGE.jpg",
  at: 1_700_000_300_000,
});
const guessDay = Schema.decodeSync(LocalDay)("2026-11-05");
const guessIds = [3, 17, 42, 88, 120].map((id) => Schema.decodeSync(GuessQuestionId)(id));
const guessQuestion = Schema.decodeUnknownSync(GuessQuestion)({
  id: 42,
  guess: "What does {name} order at a restaurant they've never been to?",
  self: "What do you order at a restaurant you've never been to?",
  options: ["The first thing on the menu", "The waiter's pick", "Whatever's cheapest", "A burger"],
  tag: "food",
});
const guessReveal: ReadonlyArray<GuessReveal> = guessIds.map((question, index) => ({
  question,
  truth: index % 4,
  guess: index === 2 ? 0 : index % 4,
  hit: index !== 2,
}));
const guessScore = Schema.decodeUnknownSync(GuessScore)({
  weekOf: "2026-11-02",
  week: { mine: 4, partner: 7 },
  allTime: { mine: 31, partner: 12 },
  bestWeek: { mine: 14, partner: 9 },
});
const guessRound = {
  id: guessDay,
  subject: alice,
  questions: guessIds,
  closesAt: Date.UTC(2026, 10, 5, 23),
};
const riddleImage = Schema.decodeUnknownSync(MediaKey)("pairs/pair-1/notes/riddle-1.png");
// Bob's view of Alice's open riddle: no word. The first hint took two decoys away, the second
// opened the "o" of "pole".
const openRiddle = Schema.decodeUnknownSync(Riddle)({
  id: "00000000-0000-4000-8000-0000000000d1",
  drawer: alice,
  shape: [5, 4],
  tiles: ["e", "o", "r", "x", "p", "t", "n", "h", "q", "l", "o", "z"],
  revealed: [{ index: 6, letter: "o" }],
  removed: [3, 8],
  hints: 2,
  tries: 3,
  state: { _tag: "Open" },
  compact,
  image: riddleImage,
  at: 1_700_000_000_000,
});
const solvedRiddle = Schema.decodeUnknownSync(Riddle)({
  ...openRiddle,
  tries: 4,
  state: { _tag: "Solved", at: 1_700_000_090_000 },
  word: "north pole",
});
const placesToGo = Schema.decodeUnknownSync(SharedList)({
  id: "00000000-0000-4000-8000-0000000000c6",
  kind: "travel",
  title: "Places to go",
  icon: { symbol: "airplane", tint: "sky" },
  items: [
    {
      id: "00000000-0000-4000-8000-0000000000c7",
      text: "Japan",
      author: alice,
      addedAt: 1_700_000_300_000,
      doneBy: bob,
      doneAt: 1_700_000_900_000,
      country: "JP",
      visitedIn: "2026-10",
      moments: ["00000000-0000-4000-8000-0000000000d1"],
      wants: [],
    },
    {
      id: "00000000-0000-4000-8000-0000000000c8",
      text: "Kyoto",
      author: bob,
      addedAt: 1_700_000_400_000,
      country: "JP",
      place: true,
      wants: [],
    },
  ],
});
const listCommands = {
  "create-list": {
    _tag: "CreateList",
    key: listKey,
    list: groceriesId,
    kind: "groceries",
    title: "Groceries",
    icon: { symbol: "basket.fill", tint: "sage" },
  },
  "rename-list": {
    _tag: "RenameList",
    key: listKey,
    list: groceriesId,
    title: "Saturday shop",
    icon: { symbol: "cart.fill", tint: "honey" },
  },
  "delete-list": { _tag: "DeleteList", key: listKey, list: groceriesId },
  "add-item": {
    _tag: "AddItem",
    key: listKey,
    list: groceriesId,
    item: milkId,
    text: "Oat milk",
    quantity: "2",
  },
  "add-place": {
    _tag: "AddItem",
    key: listKey,
    list: groceriesId,
    item: milkId,
    text: "Lisbon",
    country: "PT",
    place: true,
  },
  "mark-been": {
    _tag: "EditItem",
    key: listKey,
    list: groceriesId,
    item: milkId,
    text: "Portugal",
    country: "PT",
    visitedIn: "2026-10",
    moments: ["00000000-0000-4000-8000-0000000000d1"],
  },
  "edit-item": {
    _tag: "EditItem",
    key: listKey,
    list: groceriesId,
    item: milkId,
    text: "Oat milk",
    note: "the barista one",
    icon: "milk",
    aisle: "dairy",
  },
  "tick-item": { _tag: "TickItem", key: listKey, list: groceriesId, item: milkId },
  "untick-item": { _tag: "UntickItem", key: listKey, list: groceriesId, item: milkId },
  "delete-item": { _tag: "DeleteItem", key: listKey, list: groceriesId, item: milkId },
  "want-item": { _tag: "WantItem", key: listKey, list: groceriesId, item: milkId, wants: true },
} as const;

const parcelId = Schema.decodeSync(ParcelId)("parcel:2000000812345678");

export const catalog: ReadonlyArray<Fixture> = [
  fixture("PairId", PairId, { default: pairId }),
  fixture("CompactStrokes", CompactStrokes, { default: compact }),
  fixture("Stroke", Stroke, { default: stroke }),
  fixture("Note", Note, {
    drawing,
    "drawing-on-paper": drawingOnPaper,
    photo,
    "photo-with-caption": photoWithCaption,
    "photo-without-caption": photoWithoutCaption,
    text,
    "text-without-paper": plainText,
    "text-stamped-and-sealed": stampedText,
    "drawing-sealed": sealedDrawing,
  }),
  fixture("DeliveryLane", DeliveryLane, {
    "web-socket": DeliveryLane.cases.WebSocket.make({}),
    "widget-push": DeliveryLane.cases.WidgetPush.make({}),
    "alert-push": DeliveryLane.cases.AlertPush.make({}),
    "timeline-refresh": DeliveryLane.cases.TimelineRefresh.make({}),
    "live-activity-push": DeliveryLane.cases.LiveActivityPush.make({}),
  }),
  fixture("CreateInviteResponse", CreateInviteResponse, {
    default: { code, expiresAt: 1_700_086_400_000 },
  }),
  fixture("ClaimInviteRequest", ClaimInviteRequest, { default: { code } }),
  fixture("ClaimReviewCodeRequest", ClaimReviewCodeRequest, { default: { code: reviewCode } }),
  fixture("ClaimInviteResponse", ClaimInviteResponse, { default: { pairId } }),
  fixture("UploadImageResponse", UploadImageResponse, { default: { image } }),
  fixture("SendNoteRequest", SendNoteRequest, {
    drawing: SendNoteRequest.cases.Drawing.make({ key: idempotencyKey, compact, image }),
    "drawing-on-paper": SendNoteRequest.cases.Drawing.make({
      key: idempotencyKey,
      compact,
      image,
      paper: "blush",
    }),
    photo: SendNoteRequest.cases.Photo.make({ key: idempotencyKey, ...photoShape }),
    "photo-with-caption": SendNoteRequest.cases.Photo.make({
      key: idempotencyKey,
      ...photoShape,
      caption: "sunset from the bridge 🌉",
    }),
    text: SendNoteRequest.cases.Text.make({
      key: idempotencyKey,
      text: "miss you already 💛",
      paper: "butter",
      ink: rose,
    }),
    "text-without-paper": SendNoteRequest.cases.Text.make({
      key: idempotencyKey,
      text: "home soon",
      ink: freeInk,
    }),
    "text-stamped-and-sealed": SendNoteRequest.cases.Text.make({
      key: idempotencyKey,
      text: "sealed with love",
      paper: "cream",
      stamp: "moon",
      seal: "rose",
      ink: rose,
    }),
    "drawing-stamped": SendNoteRequest.cases.Drawing.make({
      key: idempotencyKey,
      compact,
      image,
      stamp: "paw",
    }),
  }),
  fixture("SendNoteResponse", SendNoteResponse, { default: { note: drawing } }),
  fixture("NoteReaction", NoteReaction, { default: heart, "taken-back": takenBack }),
  fixture("ReactRequest", ReactRequest, {
    default: { note: noteId, reaction: "fire" },
    "take-back": { note: noteId },
  }),
  fixture("ReactResponse", ReactResponse, { default: { reaction: heart } }),
  fixture("ListReactionsResponse", ListReactionsResponse, {
    default: { reactions: [heart, takenBack] },
    empty: { reactions: [] },
  }),
  fixture("SharedList", SharedList, {
    default: groceries,
    watch: toWatch,
    travel: placesToGo,
  }),
  fixture("ListCommand", ListCommand, decodeSamples(ListCommand, listCommands)),
  fixture("ListsResponse", ListsResponse, {
    default: { lists: [groceries, toWatch] },
    empty: { lists: [] },
  }),
  fixture("PickTitle", PickTitle, { item: pickItem, title: pickArrival }),
  fixture("PickTonightResponse", PickTonightResponse, {
    default: {
      swipes: [
        { title: pickItem, choice: "want", at: 1_700_000_250_000 },
        { title: pickArrival, choice: "pass", at: 1_700_000_260_000 },
      ],
      partnerPicked: 3,
      matches: [pickMatch],
      match: pickMatch,
    },
    empty: { swipes: [], partnerPicked: 0, matches: [] },
  }),
  fixture("PickSwipeRequest", PickSwipeRequest, {
    default: {
      title: pickArrival,
      choice: "seen",
      name: "Arrival",
      posterPath: "/evHCf9GuBDc42KvW9DRhY7pKx11.jpg",
    },
    "without-poster": { title: pickItem, choice: "want", name: "Past Lives" },
  }),
  fixture("StoryMark", StoryMark, {
    found: {
      episode: storyEpisode,
      kind: "found",
      ref: storyId("empty-basket"),
      at: 1_700_000_300_000,
    },
    named: {
      episode: storyEpisode,
      kind: "named",
      ref: storyId("crow"),
      at: 1_700_000_310_000,
    },
  }),
  fixture("StoryResponse", StoryResponse, {
    default: {
      mine: [
        {
          episode: storyEpisode,
          kind: "found",
          ref: storyId("empty-basket"),
          at: 1_700_000_300_000,
        },
        { episode: storyEpisode, kind: "named", ref: storyId("crow"), at: 1_700_000_310_000 },
      ],
      partner: [
        { episode: storyEpisode, kind: "found", ref: storyId("sill"), at: 1_700_000_305_000 },
      ],
    },
    empty: { mine: [], partner: [] },
  }),
  fixture("SchoolResponse", SchoolResponse, {
    default: {
      tricks: [
        { trick: trickId("sit"), stars: 3, by: alice, at: 1_700_000_300_000 },
        { trick: trickId("spin"), stars: 1, by: bob, at: 1_700_000_310_000 },
        { trick: trickId("high-five"), stars: 2, by: alice, at: 1_700_000_320_000 },
      ],
      mine: { steps: routineSteps, at: 1_700_000_330_000 },
      partner: { steps: routineSteps.toReversed(), at: 1_700_000_340_000 },
    },
    empty: { tricks: [] },
  }),
  fixture("LessonRequest", LessonRequest, {
    default: { trick: trickId("spin"), stars: 2 },
  }),
  fixture("RoutineRequest", RoutineRequest, {
    default: { steps: routineSteps },
  }),
  fixture("StoryMarkRequest", StoryMarkRequest, {
    found: { episode: storyEpisode, kind: "found", ref: storyId("empty-basket") },
    named: { episode: storyEpisode, kind: "named", ref: storyId("crow") },
  }),
  fixture("PairGameMove", PairGameMove, {
    start: sudokuStart,
    set: sudokuSet,
    place: shelfPlace,
  }),
  fixture("PairGameRound", PairGameRound, {
    sudoku: { game: "sudoku", round: sudokuRound, moves: [sudokuStart, sudokuSet] },
    empty: { game: "shelf", round: shelfRound, moves: [] },
  }),
  fixture("PairGamesResponse", PairGamesResponse, {
    both: {
      rounds: [
        { game: "sudoku", round: sudokuRound, moves: [sudokuStart, sudokuSet] },
        {
          game: "shelf",
          round: shelfRound,
          moves: [{ ...sudokuStart, id: gameMoveId("b5e6f7a8-0004"), by: bob }, shelfPlace],
        },
      ],
    },
    none: { rounds: [] },
  }),
  fixture("PlayResponse", PlayResponse, {
    offered: {
      plus: "offered",
      games: [
        { game: "sudoku", access: "freeGameLeft" },
        { game: "shelf", access: "freeGameLeft" },
        { game: "keys", access: "freeGameLeft" },
        { game: "checkers", access: "locked" },
        { game: "mischief", access: "freeGameLeft" },
        { game: "story", access: "locked" },
      ],
      kitchen: {
        recipes: [
          { recipe: 0, access: "free" },
          { recipe: 8, access: "locked" },
        ],
        appliances: [
          { appliance: "stove", access: "owned" },
          { appliance: "mixer", access: "buyable" },
        ],
      },
    },
    plus: {
      plus: "active",
      games: [{ game: "checkers", access: "plus" }],
      kitchen: {
        recipes: [{ recipe: 8, access: "plus" }],
        appliances: [
          { appliance: "stove", access: "owned" },
          { appliance: "mixer", access: "plus" },
        ],
      },
    },
    closed: {
      plus: "closed",
      games: [{ game: "checkers", access: "free" }],
      kitchen: {
        recipes: [{ recipe: 8, access: "free" }],
        appliances: [{ appliance: "mixer", access: "buyable" }],
      },
    },
    // A server before the kitchen's Plus items: a phone reads every recipe as free and every
    // appliance it has not bought as for sale.
    "no-kitchen": { plus: "offered", games: [{ game: "checkers", access: "locked" }] },
  }),
  fixture("PairGameMoveRequest", PairGameMoveRequest, {
    start: { game: "sudoku", round: sudokuRound, id: sudokuStart.id, kind: "start", args: [] },
    set: { game: "sudoku", round: sudokuRound, id: sudokuSet.id, kind: "set", args: [40, 7] },
    place: {
      game: "shelf",
      round: shelfRound,
      id: shelfPlace.id,
      kind: "place",
      args: [3, 0, -1, 2],
    },
    handsOver: {
      game: "checkers",
      round: checkersRound,
      id: gameMoveId("c4d5e6f7-0007"),
      kind: "place",
      args: [42, 35],
      handsOver: true,
    },
  }),
  fixture("GuessQuestion", GuessQuestion, { default: guessQuestion }),
  fixture("GuessCatalogResponse", GuessCatalogResponse, {
    default: { version: "0976f7f2a2079c4f", questions: [guessQuestion] },
  }),
  fixture("GuessResponse", GuessResponse, {
    waiting: {
      round: guessRound,
      answers: [
        { question: guessIds[0]!, option: 2 },
        { question: guessIds[1]!, option: 0 },
      ],
      partnerAnswered: 5,
      score: guessScore,
    },
    revealed: {
      round: guessRound,
      answers: guessReveal.map(({ question, truth }) => ({ question, option: truth })),
      partnerAnswered: 5,
      reveal: guessReveal,
      score: guessScore,
    },
  }),
  fixture("GuessAnswerRequest", GuessAnswerRequest, {
    default: { round: guessDay, question: guessIds[0]!, option: 3 },
  }),
  fixture("Riddle", Riddle, {
    "open-for-guesser": openRiddle,
    "open-for-drawer": { ...openRiddle, word: solvedRiddle.word! },
    solved: solvedRiddle,
    "given-up": { ...solvedRiddle, state: { _tag: "GivenUp", at: 1_700_000_090_000 } },
  }),
  fixture("RiddlesResponse", RiddlesResponse, {
    default: { open: [openRiddle], ended: [solvedRiddle], series: 3, best: 7 },
    empty: { open: [], ended: [], series: 0, best: 0 },
  }),
  fixture("SendRiddleRequest", SendRiddleRequest, {
    default: { id: openRiddle.id, word: "North Pole", compact, image: riddleImage },
  }),
  fixture("GuessRiddleRequest", GuessRiddleRequest, {
    default: { key: idempotencyKey, guess: "north pole" },
  }),
  fixture("GuessRiddleResponse", GuessRiddleResponse, {
    wrong: { riddle: openRiddle, right: false },
    right: { riddle: solvedRiddle, right: true },
  }),
  fixture("TitleSearchResponse", TitleSearchResponse, {
    default: {
      results: [
        {
          kind: "movie",
          tmdb: 329865,
          title: "Arrival",
          year: 2016,
          posterPath: "/evHCf9GuBDc42KvW9DRhY7pKx11.jpg",
          rating: 7.6,
          runtime: 116,
        },
        { kind: "tv", tmdb: 95396, title: "Severance", year: 2022, seasons: 2 },
        { kind: "movie", tmdb: 2, title: "The Arrival" },
      ],
    },
    empty: { results: [] },
  }),
  fixture("TitleDetails", TitleDetails, {
    movie: {
      kind: "movie",
      tmdb: 329865,
      title: "Arrival",
      year: 2016,
      posterPath: "/evHCf9GuBDc42KvW9DRhY7pKx11.jpg",
      rating: 7.6,
      runtime: 116,
      backdropPath: "/yIZ1xendyqKvY3FGeeUYUd5X9Mm.jpg",
      overview: "A linguist is asked to talk with visitors.",
      genres: ["Drama", "Science Fiction"],
      watch: {
        country: "PT",
        link: "https://www.themoviedb.org/movie/329865/watch?locale=PT",
        stream: [{ id: 8, name: "Netflix", logoPath: "/pbpMk2JmcoNnQwx5JGpXngfoWtp.jpg" }],
        rentOrBuy: [{ id: 2, name: "Apple TV" }],
      },
    },
    "show-nowhere": {
      kind: "tv",
      tmdb: 95396,
      title: "Severance",
      seasons: 2,
      overview: "",
      genres: [],
      watch: { country: "SE", stream: [], rentOrBuy: [] },
    },
  }),
  fixture("ChangeListRequest", ChangeListRequest, {
    default: Schema.decodeUnknownSync(ChangeListRequest)({
      change: listCommands["tick-item"],
      utcOffsetSeconds: 3600,
    }),
    "without-offset": Schema.decodeUnknownSync(ChangeListRequest)({
      change: listCommands["add-item"],
    }),
  }),
  fixture("GiftWish", GiftWish, { default: braceletWish, received: sunflowers }),
  fixture("GiftsResponse", GiftsResponse, {
    default: {
      wishes: [braceletWish, sunflowers],
      plans: [{ wish: idempotencyKey, stage: "planning" }],
      surprise: true,
      loves: [{ user: alice, loves: aliceLoves }],
    },
    empty: { wishes: [], plans: [], surprise: false, loves: [] },
  }),
  fixture("SaveGiftWishRequest", SaveGiftWishRequest, {
    default: {
      id: idempotencyKey,
      title: "Silver charm bracelet",
      link: "https://example.com/bracelet",
      price: "$65",
      note: "the one with the little moon",
      mostWanted: true,
    },
    occasion: {
      id: idempotencyKey,
      title: "Peonies",
      link: "",
      price: "",
      note: "",
      mostWanted: false,
      occasion: { title: "Our anniversary", date: 1_700_600_000_000 },
    },
  }),
  fixture("DeleteGiftWishRequest", DeleteGiftWishRequest, { default: { id: idempotencyKey } }),
  fixture("SetGiftPlanRequest", SetGiftPlanRequest, {
    default: { wish: idempotencyKey, stage: "bought" },
    release: { wish: idempotencyKey },
  }),
  fixture("MarkGiftReceivedRequest", MarkGiftReceivedRequest, {
    default: { wish: idempotencyKey, received: true },
  }),
  fixture("SaveLovesRequest", SaveLovesRequest, { default: { loves: aliceLoves } }),
  fixture("InstallReport", InstallReport, {
    default: { installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90", referrer: "direct" },
    linked: {
      installId: "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90",
      referrer: "invite-link",
      campaign: "spring-letters",
      storefront: "FRA",
    },
  }),
  fixture("ReportEventsRequest", ReportEventsRequest, {
    default: { events: ["AppOpened", "WidgetAdded"] },
    none: { events: [] },
    detailed: {
      events: [
        { name: "AppOpened" },
        { name: "CatChosen", detail: "marmalade" },
        { name: "NoteOpened", detail: "widget" },
        { name: "ShopItemBought", detail: "fairy-lights", value: 40 },
        "CatPetted",
      ],
    },
    identified: {
      events: [
        { id: "1B4E28BA-2FA1-41D2-883F-0016D3CCA427", name: "CatCalled" },
        {
          id: "2C5F39CB-3AB2-42E3-994A-1127E4DDB538",
          name: "StreakMilestoneSeen",
          detail: "ember",
        },
      ],
    },
  }),
  fixture("StatusResponse", StatusResponse, {
    normal: { status: { maintenance: { active: false } } },
    maintenance: { status: maintenanceStatus },
    "update-and-notice": {
      status: {
        maintenance: { active: false },
        minVersion: "1.2.0+14",
        notice: { key: "notice.slow-notes", text: "Notes may be slow tonight." },
      },
    },
    "analytics-off": {
      status: { maintenance: { active: false }, analytics: { enabled: false } },
    },
  }),
  fixture("MaintenanceResponse", MaintenanceResponse, {
    default: { error: "maintenance", status: maintenanceStatus },
  }),
  fixture("FlagsResponse", FlagsResponse, {
    "with-status": {
      flags: [{ key: experimentKey, variant: variantId }],
      status: maintenanceStatus,
    },
    default: {
      flags: [
        { key: experimentKey, variant: variantId },
        { key: otherExperimentKey, variant: otherVariantId },
      ],
    },
    none: { flags: [] },
  }),
  fixture("ListNotesResponse", ListNotesResponse, {
    default: {
      notes: [
        { seq: 1, note: drawing },
        { seq: 2, note: photo },
        { seq: 3, note: text },
      ],
    },
  }),
  fixture("AuthChallengeResponse", AuthChallengeResponse, {
    default: { nonce, expiresAt: 1_700_000_300_000 },
  }),
  fixture("SignInWithAppleRequest", SignInWithAppleRequest, { default: { identityToken } }),
  fixture("SignInAnonymouslyRequest", SignInAnonymouslyRequest, { default: { accountKey } }),
  fixture("AccountResponse", AccountResponse, {
    anonymous: { userId: alice, linked: false },
    linked: { userId: alice, linked: true },
    "partner-left": {
      userId: alice,
      linked: false,
      partnerLeft: { reason: "account-deleted", at: 1_700_000_400_000 },
    },
    "pair-ended": {
      userId: alice,
      linked: false,
      pairEnded: { reason: "partner-unpaired", at: 1_700_000_400_000 },
      kept: { coins: 70, pieces: 3 },
    },
  }),
  fixture("DeleteAccountRequest", DeleteAccountRequest, {
    anonymous: {},
    linked: { appleAuthorizationCode: "c0ffee.0.abcd.code" },
  }),
  fixture("BlockedResponse", BlockedResponse, {
    empty: { blocked: [] },
    named: {
      blocked: [
        { userId: bob, displayName: Schema.decodeSync(DisplayName)("Ben"), at: 1_700_000_400_000 },
        { userId: alice, at: 1_700_000_300_000 },
      ],
    },
  }),
  fixture("ReportPartnerRequest", ReportPartnerRequest, {
    reason: { reason: "spam" },
    "with-details": { reason: "harassment", details: "Keeps sending me messages I asked to stop." },
    note: { reason: "inappropriate", noteId },
  }),
  fixture("SessionResponse", SessionResponse, {
    default: { sessionToken, expiresAt: 1_707_776_000_000, userId: alice, deviceId },
  }),
  fixture("RegisterPushTokenRequest", RegisterPushTokenRequest, {
    alert: { kind: "alert", environment: "production", token: pushToken },
    widget: { kind: "widget", environment: "sandbox", token: pushToken },
    "live-activity": { kind: "liveactivity", environment: "production", token: pushToken },
  }),
  fixture("ApiError", ApiError, {
    unauthorized: ApiError.cases.Unauthorized.make({}),
    "invalid-request": ApiError.cases.InvalidRequest.make({}),
    unavailable: ApiError.cases.Unavailable.make({}),
    "not-found": ApiError.cases.NotFound.make({}),
    "invalid-invite": ApiError.cases.InvalidInvite.make({}),
    "invalid-invite-expired": ApiError.cases.InvalidInvite.make({ reason: "expired" }),
    "already-paired": ApiError.cases.AlreadyPaired.make({}),
    "apple-id-in-use": ApiError.cases.AppleIdInUse.make({}),
    "invalid-purchase": ApiError.cases.InvalidPurchase.make({}),
    "ink-not-owned": ApiError.cases.InkNotOwned.make({ ink: rose }),
    "postage-not-owned": ApiError.cases.PostageNotOwned.make({ postage: "seal-rose" }),
    "not-enough-coins": ApiError.cases.NotEnoughCoins.make({ needed: 60, have: 25 }),
    "already-owned": ApiError.cases.AlreadyOwned.make({ itemId: "ink-rose" }),
    "collection-incomplete": ApiError.cases.CollectionIncomplete.make({ collection: cozyAutumn }),
    "layout-refused": ApiError.cases.LayoutRefused.make({ reason: "occupied" }),
    "gift-taken": ApiError.cases.GiftTaken.make({ day: giftDay }),
    "bonus-taken": ApiError.cases.BonusTaken.make({ collection: cozyAutumn }),
    "cat-not-adopted": ApiError.cases.CatNotAdopted.make({}),
    "streak-not-restorable": ApiError.cases.StreakNotRestorable.make({}),
    "price-changed": ApiError.cases.PriceChanged.make({ price: 560 }),
    "subscription-taken": ApiError.cases.SubscriptionTaken.make({}),
    "parcel-opened": ApiError.cases.ParcelOpened.make({}),
  }),
  fixture("CoinEntry", CoinEntry, {
    default: earnEntry,
    spend: spendEntry,
    purchase: purchaseEntry,
    refund: refundEntry,
    admin: adminEntry,
  }),
  fixture("CoinsResponse", CoinsResponse, {
    default: { balance: 65, entries: [earnEntry, spendEntry] },
    "in-debt": { balance: -480, entries: [earnEntry, purchaseEntry, spendEntry, refundEntry] },
    empty: { balance: 0, entries: [] },
  }),
  fixture("BuyRequest", BuyRequest, {
    default: { id: idempotencyKey, item: rose },
    "expected-price": { id: idempotencyKey, item: rose, expectedPrice: 60 },
  }),
  fixture("BuyResponse", BuyResponse, {
    default: { entry: spendEntry, balance: 65, granted: [rose], owned: [freeInk, rose] },
  }),
  fixture("Ink", Ink, { free: catalogInk("ink-graphite"), default: catalogInk("ink-rose") }),
  fixture("InksResponse", InksResponse, {
    default: { inks, owned: [freeInk, rose] },
    "free-only": { inks, owned: [freeInk] },
  }),
  fixture("DateIdea", DateIdea, { default: blanketFort, "with-cat": catTrick }),
  fixture("DateCatalogResponse", DateCatalogResponse, {
    default: { version: "0123456789abcdef", ideas: [blanketFort, catTrick] },
    empty: { version: "fedcba9876543210", ideas: [] },
  }),
  fixture("ShopCatalogItem", ShopCatalogItem, {
    default: cloudArmchair,
    "sale-and-picture": sunsetPrint,
  }),
  fixture("ShopCatalogResponse", ShopCatalogResponse, {
    default: { version: "0123456789abcdef", items: [cloudArmchair, sunsetPrint] },
    empty: { version: "fedcba9876543210", items: [] },
  }),
  fixture("ShopOffer", ShopOffer, {
    ink: ShopOffer.cases.Ink.make({ ink: rose }),
    item: ShopOffer.cases.Item.make({ item: tower }),
    set: ShopOffer.cases.Set.make({ set: readingNook }),
    treat: ShopOffer.cases.Treat.make({}),
    postage: ShopOffer.cases.Postage.make({ postage: "stamp-moon" }),
    appliance: ShopOffer.cases.Appliance.make({ appliance: "oven" }),
  }),
  fixture("ShopResponse", ShopResponse, {
    "in-debt": {
      balance: -480,
      inks: [freeInk, rose],
      items: [lamp, rug, tower],
      wishlist: [yarn],
      giftDay,
      bonuses: [cozyAutumn],
    },
    default: {
      balance: 65,
      inks: [freeInk, rose],
      items: [lamp, rug, tower],
      wishlist: [yarn],
      giftDay,
      bonuses: [cozyAutumn],
    },
    new: { balance: 560, inks: [freeInk], items: [lamp, rug], wishlist: [], bonuses: [] },
    postage: {
      balance: 25,
      inks: [freeInk],
      items: [lamp, rug],
      postage: ["stamp-moon", "seal-rose"],
      wishlist: [],
      bonuses: [],
    },
    appliances: {
      balance: 40,
      inks: [freeInk],
      items: [lamp, rug],
      appliances: ["stove", "oven"],
      wishlist: [],
      bonuses: [],
    },
  }),
  fixture("OrderRequest", OrderRequest, {
    default: { id: idempotencyKey, offer: ShopOffer.cases.Item.make({ item: tower }) },
    treat: { id: idempotencyKey, offer: ShopOffer.cases.Treat.make({}) },
    postage: {
      id: idempotencyKey,
      offer: ShopOffer.cases.Postage.make({ postage: "seal-rose" }),
      expectedPrice: 45,
    },
    appliance: {
      id: idempotencyKey,
      offer: ShopOffer.cases.Appliance.make({ appliance: "stove" }),
      expectedPrice: 90,
    },
    "expected-price": {
      id: idempotencyKey,
      offer: ShopOffer.cases.Item.make({ item: tower }),
      expectedPrice: 540,
    },
    "local-day": {
      id: idempotencyKey,
      offer: ShopOffer.cases.Item.make({ item: yarn }),
      utcOffsetSeconds: 3600,
    },
  }),
  fixture("OrderResponse", OrderResponse, {
    default: {
      entry: { ...spendEntry, amount: -540, ref: "tower" },
      shop: {
        balance: 65,
        inks: [freeInk],
        items: [lamp, rug, tower],
        wishlist: [],
        bonuses: [],
      },
    },
    postage: {
      entry: { ...spendEntry, amount: -30, ref: "stamp-moon" },
      shop: {
        balance: 35,
        inks: [freeInk],
        items: [lamp, rug],
        postage: ["stamp-moon"],
        wishlist: [],
        bonuses: [],
      },
    },
    appliance: {
      entry: { ...spendEntry, amount: -90, ref: "appliance-stove" },
      shop: {
        balance: 10,
        inks: [freeInk],
        items: [lamp, rug],
        appliances: ["stove"],
        wishlist: [],
        bonuses: [],
      },
    },
  }),
  fixture("GiftReward", GiftReward, {
    coins: GiftReward.cases.Coins.make({ coins: 30 }),
    item: GiftReward.cases.Item.make({ item: yarn }),
  }),
  fixture("OpenGiftRequest", OpenGiftRequest, { default: { utcOffsetSeconds: 3600 }, empty: {} }),
  fixture("OpenGiftResponse", OpenGiftResponse, {
    default: {
      entry: giftEntry,
      reward: GiftReward.cases.Coins.make({ coins: 30 }),
      shop: {
        balance: 590,
        inks: [freeInk],
        items: [lamp, rug],
        wishlist: [],
        giftDay,
        bonuses: [],
      },
    },
    item: {
      entry: giftItemEntry,
      reward: GiftReward.cases.Item.make({ item: yarn }),
      shop: {
        balance: 560,
        inks: [freeInk],
        items: [lamp, rug, yarn],
        wishlist: [],
        giftDay,
        bonuses: [],
      },
    },
  }),
  fixture("ClaimBonusRequest", ClaimBonusRequest, { default: { collection: cozyAutumn } }),
  fixture("ClaimBonusResponse", ClaimBonusResponse, {
    default: {
      entry: bonusEntry,
      shop: {
        balance: 710,
        inks: [freeInk],
        items: [lamp, rug],
        wishlist: [],
        bonuses: [cozyAutumn],
      },
    },
  }),
  fixture("EarnEvent", EarnEvent, {
    "wish-received": EarnEvent.cases.WishReceived.make({ wish: earnRef("wish-1") }),
    "date-matched": EarnEvent.cases.DateMatched.make({ idea: earnRef("idea-1") }),
    "date-rated": EarnEvent.cases.DateRated.make({ plan: earnRef("plan-1") }),
    "list-ticked": EarnEvent.cases.ListTicked.make({ item: earnRef("item-1") }),
    "moment-added": EarnEvent.cases.MomentAdded.make({ moment: earnRef("moment-1") }),
    "note-added": EarnEvent.cases.NoteAdded.make({ note: earnRef("note-1") }),
    "guess-hit": EarnEvent.cases.GuessHit.make({ round: guessDay, question: 42 }),
    "round-played": EarnEvent.cases.RoundPlayed.make({ round: guessDay }),
  }),
  fixture("EarnRequest", EarnRequest, {
    default: { event: { _tag: "ListTicked", item: earnRef("item-1") }, utcOffsetSeconds: -18000 },
    "no-clock": { event: { _tag: "WishReceived", wish: earnRef("wish-1") } },
  }),
  fixture("EarnResponse", EarnResponse, {
    default: { balance: 565, entry: listEarnEntry },
    capped: { balance: 575 },
  }),
  fixture("WishRequest", WishRequest, {
    wished: { item: tower, wished: true },
    unwished: { item: tower, wished: false },
  }),
  fixture("PairResponse", PairResponse, {
    default: { pairId, members: [alice, bob], moods: [missingAlice, sleepy] },
    "no-moods": { pairId, members: [alice, bob], moods: [] },
    profile: {
      pairId,
      members: [alice, bob],
      moods: [],
      names: [{ userId: bob, displayName: Schema.decodeSync(DisplayName)("Sam") }],
      togetherSince: giftDay,
      pairedAt: 1_760_000_000_000,
    },
    "drawing-widget": { pairId, members: [alice, bob], moods: [], partnerHasDrawingWidget: true },
  }),
  fixture("SetDisplayNameRequest", SetDisplayNameRequest, {
    default: { displayName: Schema.decodeSync(DisplayName)("Alex") },
    cleared: { displayName: null },
  }),
  fixture("SetTogetherSinceRequest", SetTogetherSinceRequest, {
    default: { day: giftDay },
    "if-unset": { day: giftDay, ifUnset: true },
  }),
  fixture("MoodCheckIn", MoodCheckIn, { default: sleepy, "with-note": missingAlice }),
  fixture("LoveStreak", LoveStreak, {
    default: { days: 0, best: 0 },
    alive: { days: 12, best: 30, lastDay: giftDay, restoredOn: giftDay },
    "half-lit": {
      days: 4,
      best: 9,
      lastDay: dayBeforeGift,
      marks: [{ user: alice, day: giftDay }],
    },
  }),
  fixture("WeeklyRecapResponse", WeeklyRecapResponse, {
    default: {
      _tag: "Ready",
      week: recapWeek,
      counts: {
        drawings: 5,
        photos: 2,
        words: 4,
        games: 9,
        care: 14,
        pieces: 1,
        daysTogether: 5,
        quizzes: 1,
      },
      insights: {
        _tag: "Active",
        lines: [
          { _tag: "BusiestEvening", weekday: 4 },
          { _tag: "TopGame", game: drawGuessGame, rounds: 6 },
          { _tag: "MostNotes", notes: 11 },
          { _tag: "NoteKind", kind: "Drawing" },
        ],
      },
    },
    offered: {
      _tag: "Ready",
      week: recapWeek,
      counts: {
        drawings: 0,
        photos: 0,
        words: 3,
        games: 0,
        care: 2,
        pieces: 0,
        daysTogether: 2,
        quizzes: 0,
      },
      insights: { _tag: "Offered" },
    },
    closed: {
      _tag: "Ready",
      week: recapWeek,
      counts: {
        drawings: 1,
        photos: 0,
        words: 0,
        games: 2,
        care: 0,
        pieces: 0,
        daysTogether: 1,
        quizzes: 0,
      },
      insights: { _tag: "Closed" },
    },
    "nothing-clear": {
      _tag: "Ready",
      week: recapWeek,
      counts: {
        drawings: 1,
        photos: 1,
        words: 1,
        games: 1,
        care: 1,
        pieces: 0,
        daysTogether: 1,
        quizzes: 0,
      },
      insights: { _tag: "Active", lines: [] },
    },
    quiet: { _tag: "Quiet", week: recapWeek },
  }),
  fixture("StreakResponse", StreakResponse, {
    default: { streak: { days: 4, best: 4, lastDay: giftDay } },
  }),
  fixture("RecordStreakDayRequest", RecordStreakDayRequest, {
    default: { at: 1_700_000_004_000, utcOffsetSeconds: 3600 },
  }),
  fixture("RestoreStreakRequest", RestoreStreakRequest, {
    default: { utcOffsetSeconds: -18000 },
  }),
  fixture("SetMoodRequest", SetMoodRequest, {
    default: { mood: "happy" },
    "with-note": { mood: "busy", note: "  deadline till 6  " },
  }),
  fixture("DemoPartnerResponse", DemoPartnerResponse, {
    default: { paired: true },
    unpaired: { paired: false },
  }),
  // A JWS's shape only: never signed by anyone.
  fixture("PurchaseRequest", PurchaseRequest, {
    default: {
      signedTransaction: "eyJhbGciOiJFUzI1NiJ9.eyJ0cmFuc2FjdGlvbklkIjoiMSJ9.c2lnbmF0dXJl",
    },
  }),
  fixture("MockPurchaseRequest", MockPurchaseRequest, {
    purchase: {
      productId: "com.ourio.app.coins.100",
      transactionId: "mock-6f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f",
      kind: "purchase",
    },
    refund: {
      productId: "com.ourio.app.coins.100",
      transactionId: "mock-6f1c2d3e-4a5b-4c6d-8e7f-0a1b2c3d4e5f",
      kind: "refund",
    },
  }),
  fixture("PlusState", PlusState, {
    none: PlusState.cases.None.make({}),
    active: PlusState.cases.Active.make({ plan: "monthly", renewsOn: "2026-12-12T09:00:00.000Z" }),
    trial: PlusState.cases.Trial.make({ plan: "yearly", endsOn: "2026-12-06T09:00:00.000Z" }),
    ending: PlusState.cases.Ending.make({ plan: "yearly", until: "2027-11-12T09:00:00.000Z" }),
    grace: PlusState.cases.Grace.make({ plan: "monthly" }),
    shared: PlusState.cases.Shared.make({}),
    ended: PlusState.cases.Ended.make({}),
  }),
  fixture("ParcelOffer", ParcelOffer, {
    item: ParcelOffer.cases.Item.make({ item: yarn }),
    ink: ParcelOffer.cases.Ink.make({ ink: rose }),
    postage: ParcelOffer.cases.Postage.make({ postage: "seal-rose" }),
  }),
  fixture("PlusResponse", PlusResponse, {
    default: {
      state: { _tag: "Active", plan: "monthly", renewsOn: "2026-12-12T09:00:00.000Z" },
      parcels: [{ id: parcelId, arrived: "2026-11-12T09:00:00.000Z" }],
      opened: 3,
      nextParcel: "2026-12-12T09:00:00.000Z",
      bothPay: false,
      choicesLeft: 21,
    },
    partner: {
      state: { _tag: "Shared" },
      parcels: [],
      opened: 4,
      bothPay: false,
      choicesLeft: 20,
    },
    none: { state: { _tag: "None" }, parcels: [], opened: 0, bothPay: false, choicesLeft: 24 },
    trial: {
      state: { _tag: "Trial", plan: "yearly", endsOn: "2026-12-06T09:00:00.000Z" },
      parcels: [],
      opened: 0,
      nextParcel: "2026-12-06T09:00:00.000Z",
      bothPay: false,
      choicesLeft: 33,
    },
  }),
  fixture("SubscribeRequest", SubscribeRequest, {
    default: { signedTransaction: "eyJhbGciOiJFUzI1NiJ9.e30.c2ln" },
    renewal: {
      signedTransaction: "eyJhbGciOiJFUzI1NiJ9.e30.c2ln",
      signedRenewalInfo: "eyJhbGciOiJFUzI1NiJ9.e30.cmVu",
    },
  }),
  fixture("MockPlusRequest", MockPlusRequest, {
    default: { plan: "monthly", transactionId: "mock-plus-1", kind: "subscribe" },
    refund: { plan: "yearly", transactionId: "mock-plus-2", kind: "refund" },
    trial: { plan: "yearly", transactionId: "mock-plus-3", kind: "trial" },
  }),
  fixture("OpenParcelRequest", OpenParcelRequest, {
    default: { parcel: parcelId, offer: { _tag: "Item", item: yarn } },
  }),
  fixture("OpenParcelResponse", OpenParcelResponse, {
    default: {
      plus: { state: { _tag: "Shared" }, parcels: [], opened: 1, bothPay: false, choicesLeft: 23 },
      shop: { balance: 65, inks: [freeInk], items: [lamp, rug, yarn], wishlist: [], bonuses: [] },
    },
  }),
  fixture("PurchaseResponse", PurchaseResponse, {
    default: {
      transactionId: "2000000812345678",
      productId: "com.ourio.app.coins.550",
      coins: 550,
      balance: 1234,
      duplicate: false,
    },
    duplicate: {
      transactionId: "2000000812345678",
      productId: "com.ourio.app.coins.550",
      coins: 550,
      balance: 1234,
      duplicate: true,
    },
  }),
  fixture("PurchasesResponse", PurchasesResponse, {
    default: {
      balance: 550,
      entries: [
        {
          id: "purchase:2000000812345678",
          kind: "purchase",
          amount: 100,
          productId: "com.ourio.app.coins.100",
          at: "2026-11-04T15:00:00.000Z",
        },
        {
          id: "purchase:2000000812345679",
          kind: "purchase",
          amount: 550,
          productId: "com.ourio.app.coins.550",
          at: "2026-11-04T15:05:00.000Z",
        },
        {
          id: "refund:2000000812345678",
          kind: "refund",
          amount: -100,
          productId: "com.ourio.app.coins.100",
          at: "2026-11-05T09:30:00.000Z",
        },
      ],
    },
    empty: { balance: 0, entries: [] },
  }),
  fixture("AppStoreNotificationRequest", AppStoreNotificationRequest, {
    default: { signedPayload: "eyJhbGciOiJFUzI1NiJ9.eyJub3RpZmljYXRpb25UeXBlIjoiUkVGVU5EIn0.c2ln" },
  }),
  fixture("OnboardingStep", OnboardingStep, {
    single: ageStep,
    multi: goalsStep,
    range: rangeStep,
    text: nameStep,
  }),
  fixture("OnboardingAnswer", OnboardingAnswer, {
    skipped: onboardingAnswer({ _tag: "Skipped" }),
    single: onboardingAnswer({ _tag: "Single", option: "age-25-34" }),
    multi: onboardingAnswer({ _tag: "Multi", options: ["widgets", "raise-pet"] }),
    range: onboardingAnswer({ _tag: "Range", value: 3 }),
    text: onboardingAnswer({ _tag: "Text", text: "Лев 💛" }),
  }),
  fixture("OnboardingResponse", OnboardingResponse, {
    default: {
      version: Schema.decodeUnknownSync(OnboardingResponse.fields.version)("2026-11-04"),
      steps: [ageStep, goalsStep, rangeStep, nameStep],
    },
  }),
  fixture("SaveOnboardingAnswerRequest", SaveOnboardingAnswerRequest, {
    single: Schema.decodeUnknownSync(SaveOnboardingAnswerRequest)({
      version: "2026-11-04",
      stepId: "age",
      answer: { _tag: "Single", option: "age-25-34" },
      answeredAt: 1_700_000_000_000,
    }),
    skipped: Schema.decodeUnknownSync(SaveOnboardingAnswerRequest)({
      version: "2026-11-04",
      stepId: "cat_name",
      answer: { _tag: "Skipped" },
      answeredAt: 1_700_000_001_000,
    }),
  }),
  fixture(
    "CatEvent",
    CatEvent,
    Object.fromEntries(
      (Object.keys(catEvents) as Array<keyof typeof catEvents>).map((name) => [
        name,
        catEvent(name),
      ]),
    ),
  ),
  fixture("CatEntry", CatEntry, {
    default: catEntry(3, "game-played"),
    "note-shared": catEntry(4, "note-shared", bob),
  }),
  fixture("CatProfile", CatProfile, {
    default: catProfile,
    "with-pronouns": Schema.decodeUnknownSync(CatProfile)({ ...catProfile, pronouns: "he" }),
  }),
  fixture("CatTemper", CatTemper, { default: catTemper }),
  fixture("CatNeeds", CatNeeds, { default: catNeeds, missing: lonelyCatNeeds }),
  fixture("CatResponse", CatResponse, {
    default: { cat: catProfile, temper: catTemper, needs: lonelyCatNeeds, lastSeq: 4 },
    "not-adopted": {
      temper: { curious: 0.5, lazy: 0.5, cuddly: 0.5 },
      needs: { ...catNeeds, full: 0.7, rested: 0.7, loved: 0.7, playful: 0.7, mood: 0.7 },
      lastSeq: 0,
    },
  }),
  fixture("SaveCatRequest", SaveCatRequest, {
    default: Schema.decodeUnknownSync(SaveCatRequest)({
      name: "Мочи 🐾",
      look: { model: "detailed", coat: "greyWhite" },
      utcOffsetSeconds: -18_000,
    }),
    "with-pronouns": Schema.decodeUnknownSync(SaveCatRequest)({
      name: "Tofu",
      pronouns: "they",
      look: { model: "detailed", coat: "greyWhite" },
      utcOffsetSeconds: 3600,
    }),
  }),
  fixture("SetCatNudgesRequest", SetCatNudgesRequest, {
    default: { on: false },
    on: { on: true },
  }),
  fixture("RecordCatEventRequest", RecordCatEventRequest, {
    fed: { id: idempotencyKey, event: catEvent("fed") },
    "game-played": { id: idempotencyKey, event: catEvent("game-played") },
  }),
  fixture("RecordCatEventResponse", RecordCatEventResponse, {
    default: { entry: catEntry(1, "fed"), temper: catTemper, needs: catNeeds },
  }),
  fixture("CatJournalResponse", CatJournalResponse, {
    default: { entries: [catEntry(1, "fed"), catEntry(2, "petted", bob)] },
    empty: { entries: [] },
  }),
  fixture("ActivityEvent", ActivityEvent, decodeSamples(ActivityEvent, activityEvents)),
  fixture("ActivityTarget", ActivityTarget, decodeSamples(ActivityTarget, activityTargets)),
  fixture("ActivityItem", ActivityItem, {
    default: fedItem,
    mine: drawingItem,
    "without-target": refundItem,
  }),
  fixture("ActivityResponse", ActivityResponse, {
    default: {
      items: [fedItem, drawingItem],
      next: drawingItem.cursor,
      head: fedItem.cursor,
      unread: 1,
    },
    last: { items: [refundItem], head: fedItem.cursor, unread: 0 },
    empty: { items: [], unread: 0 },
  }),
  fixture("MarkActivityReadRequest", MarkActivityReadRequest, {
    default: { upTo: activityCursor },
  }),
  fixture("ActivityUnreadResponse", ActivityUnreadResponse, { default: { unread: 3 } }),
  fixture("ClientMessage", ClientMessage, {
    resume: ClientMessage.cases.Resume.make({ lastSeq: 7 }),
    "resume-with-cat": ClientMessage.cases.Resume.make({ lastSeq: 7, lastCatSeq: 3 }),
    "resume-with-activity": ClientMessage.cases.Resume.make({
      lastSeq: 7,
      lastCatSeq: 3,
      activity: true,
    }),
    "resume-with-reactions": ClientMessage.cases.Resume.make({
      lastSeq: 7,
      activity: true,
      lastReactionRev: 2,
    }),
    "resume-with-shop": ClientMessage.cases.Resume.make({ lastSeq: 7, activity: true, shop: true }),
    "resume-with-lists": ClientMessage.cases.Resume.make({
      lastSeq: 7,
      activity: true,
      shop: true,
      lists: true,
    }),
    "resume-with-moods": ClientMessage.cases.Resume.make({
      lastSeq: 7,
      activity: true,
      lastReactionRev: 2,
      moods: true,
    }),
    "resume-with-guess": ClientMessage.cases.Resume.make({ lastSeq: 7, lists: true, guess: true }),
    "resume-with-riddle": ClientMessage.cases.Resume.make({ lastSeq: 7, riddle: true }),
    "resume-with-streak": ClientMessage.cases.Resume.make({ lastSeq: 7, streak: true }),
    "resume-with-games": ClientMessage.cases.Resume.make({ lastSeq: 7, games: true }),
    stroke: ClientMessage.cases.Stroke.make({ stroke }),
    presence: ClientMessage.cases.Presence.make({ state: "drawing" }),
    "stroke-begin": ClientMessage.cases.StrokeBegin.make({ id: 3, color: "#7B4FE0", width: 14 }),
    "stroke-points": ClientMessage.cases.StrokePoints.make({ id: 3, points: stroke.points }),
    "stroke-end": ClientMessage.cases.StrokeEnd.make({ id: 3 }),
    clear: ClientMessage.cases.Clear.make({}),
    "strokes-shown": ClientMessage.cases.StrokesShown.make({
      strokes: [{ id: 3, color: "#7B4FE0", width: 14, points: stroke.points }],
    }),
    "strokes-kept": ClientMessage.cases.StrokesKept.make({ ids: [3, 5] }),
    "game-cursor": ClientMessage.cases.GameCursor.make({
      game: "sudoku",
      round: sudokuRound,
      at: 40,
    }),
    "game-cursor-left": ClientMessage.cases.GameCursor.make({
      game: "shelf",
      round: shelfRound,
      at: -1,
    }),
  }),
  fixture("ServerMessage", ServerMessage, {
    stroke: ServerMessage.cases.Stroke.make({ seq: 8, stroke }),
    presence: ServerMessage.cases.Presence.make({ state: "idle" }),
    "presence-away": ServerMessage.cases.Presence.make({ state: "away" }),
    "note-received": ServerMessage.cases.NoteReceived.make({ seq: 9, note: photo }),
    "text-note-received": ServerMessage.cases.NoteReceived.make({ seq: 10, note: text }),
    "photo-note-received": ServerMessage.cases.NoteReceived.make({
      seq: 11,
      note: photoWithCaption,
    }),
    "stroke-begin": ServerMessage.cases.StrokeBegin.make({ id: 3, color: "#7B4FE0", width: 14 }),
    "stroke-points": ServerMessage.cases.StrokePoints.make({ id: 3, points: stroke.points }),
    "stroke-points-relayed": ServerMessage.cases.StrokePoints.make({
      id: 3,
      points: stroke.points,
      relayedAt: 1_762_300_000_123,
    }),
    "stroke-end": ServerMessage.cases.StrokeEnd.make({ id: 3 }),
    "stroke-dropped": ServerMessage.cases.StrokeDropped.make({ id: 3 }),
    clear: ServerMessage.cases.Clear.make({}),
    "strokes-shown": ServerMessage.cases.StrokesShown.make({
      strokes: [{ id: 3, color: "#7B4FE0", width: 14, points: stroke.points }],
    }),
    "strokes-kept": ServerMessage.cases.StrokesKept.make({ ids: [] }),
    "cat-entry-added": ServerMessage.cases.CatEntryAdded.make({
      entry: catEntry(5, "petted", bob),
    }),
    "cat-saved": ServerMessage.cases.CatSaved.make({ cat: catProfile }),
    "activity-unread": ServerMessage.cases.ActivityUnread.make({ unread: 2 }),
    "reaction-changed": ServerMessage.cases.ReactionChanged.make({ reaction: heart }),
    "lists-changed": ServerMessage.cases.ListsChanged.make({ lists: [groceries, toWatch] }),
    "shop-changed": ServerMessage.cases.ShopChanged.make({
      shop: {
        balance: 65,
        inks: [freeInk, rose],
        items: [lamp, rug, tower],
        wishlist: [yarn],
        bonuses: [],
      },
    }),
    "mood-changed": ServerMessage.cases.MoodChanged.make({ checkIn: missingAlice }),
    "match-found": ServerMessage.cases.MatchFound.make({ match: pickMatch }),
    "guess-progress": ServerMessage.cases.GuessProgress.make({ round: guessDay, answered: 3 }),
    "guess-revealed": ServerMessage.cases.GuessRevealed.make({
      round: guessDay,
      reveal: guessReveal,
      score: guessScore,
    }),
    "riddle-changed": ServerMessage.cases.RiddleChanged.make({ riddle: openRiddle }),
    "streak-changed": ServerMessage.cases.StreakChanged.make({
      streak: { days: 12, best: 30, lastDay: giftDay, restoredOn: giftDay },
    }),
    "streak-changed-half-lit": ServerMessage.cases.StreakChanged.make({
      streak: { days: 12, best: 30, lastDay: dayBeforeGift, marks: [{ user: bob, day: giftDay }] },
    }),
    "game-moved": ServerMessage.cases.GameMoved.make({
      game: "sudoku",
      round: sudokuRound,
      move: sudokuSet,
    }),
    "game-cursor": ServerMessage.cases.GameCursor.make({
      game: "sudoku",
      round: sudokuRound,
      at: 40,
    }),
  }),
  fixture("PushPayload", PushPayload, {
    "widget-with-compact": PushPayload.cases.Widget.make({ noteId, author: alice, compact }),
    "widget-without-compact": PushPayload.cases.Widget.make({ noteId, author: bob }),
    "streak-turn": PushPayload.cases.Streak.make({
      you: alice,
      lit: false,
      streak: { days: 4, best: 9, lastDay: dayBeforeGift, marks: [{ user: bob, day: giftDay }] },
    }),
    "streak-lit": PushPayload.cases.Streak.make({
      you: bob,
      lit: true,
      streak: { days: 5, best: 9, lastDay: giftDay },
    }),
    "alert-with-compact": PushPayload.cases.Alert.make({ noteId, author: alice, compact }),
    "alert-without-compact": PushPayload.cases.Alert.make({ noteId, author: bob }),
    "widget-text": PushPayload.cases.Widget.make({
      noteId,
      author: bob,
      text: "miss you already 💛",
      paper: "butter",
    }),
    "alert-text": PushPayload.cases.Alert.make({ noteId, author: alice, text: "home soon" }),
    reaction: PushPayload.cases.Reaction.make({ noteId, by: alice, reaction: "laugh" }),
    "live-activity": PushPayload.cases.LiveActivity.make({ noteId, author: alice, compact }),
    "live-activity-on-paper": PushPayload.cases.LiveActivity.make({
      noteId,
      author: bob,
      compact,
      paper: "sky",
    }),
  }),
];
