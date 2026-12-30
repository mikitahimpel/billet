import { Schema } from "effect";
import { featureContracts, moduleEventsOf, type ModuleEventName } from "./feature-modules.ts";

/** Never a note, image, text or time (the server stamps it). Adding a name is a privacy
 * decision, listed in docs/privacy.md. */
const coreClientEventNames = [
  /** At most one per launch. */
  "AppOpened",
  /** The app left the front. detail: how long it had been there, one of four ranges. */
  "SessionEnded",
  /** A widget of this family appeared on the Home or Lock Screen. detail: the family. */
  "WidgetAdded",
  /** The last widget of this family went away. */
  "WidgetRemoved",
  /** A widget of this kind appeared on the Home or Lock Screen. detail: a `widgetKindDetails`. */
  "WidgetKindAdded",
  /** The last widget of this kind went away. */
  "WidgetKindRemoved",
  "OpeningWatched",
  "OpeningSkipped",

  "CatPetted",
  /** `treat` is the day's shared one. */
  "CatFed",
  "CatPlayed",
  "CatCalled",
  "TrickDone",
  /** A lesson earned a star. detail: the trick id (`high-five`). */
  "TrickTaught",
  /** A routine went to the partner. */
  "RoutineSent",
  "CatChosen",
  "TemperamentShown",

  "NoteOpened",

  "DecoratingOpened",
  "RoomItemPlaced",
  "RoomItemMoved",
  "RoomItemPutAway",
  /** Walls, floor or window. */
  "RoomCustomised",
  "RoomOpened",

  "ShopOpened",
  "ShopItemViewed",
  /** value: the price in coins. */
  "ShopItemBought",
  "ShopOfferViewed",
  /** value: the price in coins. */
  "ShopBundleBought",
  /** value: the coins given back. */
  "ShopPurchaseUndone",
  /** detail: `coins` or the item; value: coins. */
  "ShopDailyGiftClaimed",
  /** value: the price in coins. */
  "ShopGiftSent",

  "StreakOpened",
  "StreakMilestoneSeen",

  "WidgetButtonTapped",

  /** One session. */
  "PickTonightOpened",
  /** Dropped when an older build sends it: the server records it (`serverRecordedClientEvents`). */
  "PickTonightMatched",
  "PickTonightPlanned",

  "MouseHidden",
  "MouseFound",

  "ProfileOpened",
  "SignInPromptShown",
  "SignInPromptAnswered",

  "OnboardingStepViewed",
  /** Never the answer itself. */
  "OnboardingStepAnswered",
  "OnboardingStepSkipped",
  /** Under 13. The age answer is never sent. */
  "AgeGateStopped",

  "TipShown",
  "TipDismissed",
  "TipAction",

  /** detail: the beat id (`empty-basket`). */
  "ClueFound",
  /** detail: the episode id (`fish-plush`). */
  "CaseSolved",

  /** detail: where the share sheet sent the invite link: Messages, a copy, or anything else. */
  "InviteShared",
  /** An invite link opened the app: `app` when it was installed, `after-install` when the first
   * launch picked the link up from the clipboard. The server counts the web page as `web`. */
  "InviteLinkOpened",

  /** detail: the notification's kind (`note`, `reaction`, `streak`…). */
  "PushReceived",
  "PushOpened",

  /** detail: where the Plus paywall came up. */
  "PaywallShown",
  /** detail: the product, from its App Store id. */
  "PurchaseStarted",
  "PurchaseCompleted",
  /** detail: why, from a closed list. Never the error's text. */
  "PurchaseFailed",
  /** detail: where the paywall was; it closed, or Skip was tapped, with no purchase started. */
  "PaywallSkipped",
  /** The onboarding page that lists what is free and what is Plus. */
  "WhatYouGetShown",
  /** detail: the quiz pack's slug. */
  "QuizStarted",
  "QuizFinished",
  /** detail: which part of the couple quiz's results was opened. */
  "ReportOpened",
  /** The weekly recap's card drew a week (once per week per phone); its sheet opened. */
  "RecapShown",
  "RecapOpened",
] as const;
type CoreClientEventName = (typeof coreClientEventNames)[number];

/** Each feature module's events (feature-modules.ts), after the core names. */
const moduleEvents = moduleEventsOf(featureContracts, coreClientEventNames);
const moduleEventNames = moduleEvents.map(([name]) => name as ModuleEventName);

export const ClientEventName = Schema.Literals([...coreClientEventNames, ...moduleEventNames]);
export type ClientEventName = typeof ClientEventName.Type;

/** A catalogue id the app ships (cat, toy, item…), never a person. */
export const EventDetail = Schema.String.check(Schema.isPattern(/^[A-Za-z][A-Za-z0-9-]{0,39}$/));
export type EventDetail = typeof EventDetail.Type;

export const maxEventValue = 100_000;

/** The app's widget kinds without `com.ourio.app.`, dots as hyphens; `other` for a kind this
 * list doesn't name yet (docs/widgets.md). */
export const widgetKindDetails = [
  "cat",
  "us",
  "partner",
  "coins",
  "memory",
  "day",
  "block",
  "lock-us",
  "lock-streak",
  "lock-cat",
  "lock-partner",
  "note",
  "drawing",
  "other",
] as const;

export interface ClientEventRule {
  readonly detail: "none" | "id" | ReadonlyArray<string>;
  readonly required?: boolean;
  readonly value?: boolean;
}

const coreClientEventRules: { readonly [Name in CoreClientEventName]: ClientEventRule } = {
  AppOpened: { detail: "none" },
  /** Never the seconds. `from-1m` is one to three minutes, `from-3m` three to ten. */
  SessionEnded: { detail: ["under-1m", "from-1m", "from-3m", "from-10m"], required: true },
  /** WidgetKit's family in kebab case: `system-small`, `accessory-circular`… */
  WidgetAdded: { detail: "id", required: true },
  WidgetRemoved: { detail: "id", required: true },
  WidgetKindAdded: { detail: widgetKindDetails, required: true },
  WidgetKindRemoved: { detail: widgetKindDetails, required: true },
  OpeningWatched: { detail: "none" },
  OpeningSkipped: { detail: "none" },
  CatPetted: { detail: "none" },
  CatFed: { detail: ["treat", "food"], required: true },
  CatPlayed: { detail: "id" },
  CatCalled: { detail: "none" },
  TrickDone: { detail: "id", required: true },
  TrickTaught: { detail: "id", required: true },
  RoutineSent: { detail: "none" },
  CatChosen: { detail: "id", required: true },
  TemperamentShown: { detail: "id", required: true },
  NoteOpened: { detail: ["widget", "app"], required: true },
  DecoratingOpened: { detail: "none" },
  RoomItemPlaced: { detail: "id", required: true },
  RoomItemMoved: { detail: "id", required: true },
  RoomItemPutAway: { detail: "id", required: true },
  RoomCustomised: { detail: "id" },
  RoomOpened: { detail: ["room", "city"], required: true },
  ShopOpened: { detail: "none" },
  ShopItemViewed: { detail: "id", required: true },
  ShopItemBought: { detail: "id", required: true, value: true },
  ShopOfferViewed: { detail: "id", required: true },
  ShopBundleBought: { detail: "id", required: true, value: true },
  ShopPurchaseUndone: { detail: "id", required: true, value: true },
  ShopDailyGiftClaimed: { detail: "id", required: true, value: true },
  ShopGiftSent: { detail: "id", required: true, value: true },
  StreakOpened: { detail: "none" },
  StreakMilestoneSeen: { detail: "id", required: true },
  WidgetButtonTapped: { detail: ["pet", "treat"], required: true },
  PickTonightOpened: { detail: "none" },
  PickTonightMatched: { detail: "none" },
  PickTonightPlanned: { detail: "none" },
  MouseHidden: { detail: "none" },
  MouseFound: { detail: "none" },
  ProfileOpened: { detail: "none" },
  SignInPromptShown: { detail: "none" },
  SignInPromptAnswered: { detail: ["accepted", "dismissed"], required: true },
  OnboardingStepViewed: { detail: "id", required: true },
  OnboardingStepAnswered: { detail: "id", required: true },
  OnboardingStepSkipped: { detail: "id", required: true },
  AgeGateStopped: { detail: "none" },
  TipShown: { detail: "id", required: true },
  TipDismissed: { detail: "id", required: true },
  TipAction: { detail: "id", required: true },
  ClueFound: { detail: "id", required: true },
  CaseSolved: { detail: "id", required: true },
  InviteShared: { detail: ["messages", "copy", "other"], required: true },
  InviteLinkOpened: { detail: ["app", "after-install"], required: true },
  PushReceived: { detail: "id", required: true },
  PushOpened: { detail: "id", required: true },
  PaywallShown: { detail: "id", required: true },
  PurchaseStarted: { detail: "id", required: true },
  PurchaseCompleted: { detail: "id", required: true },
  /** `pending` is Ask to Buy or a bank's check; `unverified` by StoreKit or the server. */
  PurchaseFailed: { detail: ["cancelled", "pending", "unverified", "failed"], required: true },
  PaywallSkipped: { detail: "id", required: true },
  WhatYouGetShown: { detail: "none" },
  QuizStarted: { detail: "id", required: true },
  QuizFinished: { detail: "id", required: true },
  ReportOpened: { detail: ["side-by-side", "reading"], required: true },
  RecapShown: { detail: "none" },
  RecapOpened: { detail: "none" },
};

export const clientEventRules = {
  ...coreClientEventRules,
  ...Object.fromEntries(moduleEvents.map(([name, event]) => [name, event.rule])),
} as { readonly [Name in ClientEventName]: ClientEventRule };

/** Undefined when the event keeps its name's rule. */
export const clientEventProblem = (event: {
  readonly name: ClientEventName;
  readonly detail?: string | undefined;
  readonly value?: number | undefined;
}): string | undefined => {
  const rule = clientEventRules[event.name];
  if (event.detail === undefined) {
    if (rule.required === true) return `${event.name} needs a detail`;
  } else if (rule.detail === "none") {
    return `${event.name} takes no detail`;
  } else if (rule.detail !== "id" && !rule.detail.includes(event.detail)) {
    return `${event.name} takes one of ${rule.detail.join(", ")}`;
  }
  if (event.value !== undefined && rule.value !== true) return `${event.name} takes no value`;
  return undefined;
};

/** A random UUID the phone gives each event, so a batch retried after a lost answer counts once.
 * It says nothing about the person or the device. */
export const ClientEventId = Schema.String.check(
  Schema.isPattern(/^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$/),
);
export type ClientEventId = typeof ClientEventId.Type;

/** `id` is absent from builds before 1.0.1; those events are counted as often as they come. */
export const ClientEvent = Schema.Struct({
  id: Schema.optional(ClientEventId),
  name: ClientEventName,
  detail: Schema.optional(EventDetail),
  value: Schema.optional(
    Schema.Int.check(Schema.isGreaterThanOrEqualTo(0), Schema.isLessThanOrEqualTo(maxEventValue)),
  ),
}).check(Schema.makeFilter((event) => clientEventProblem(event) ?? true));
export type ClientEvent = typeof ClientEvent.Type;

/** `AccountDeleted` is declared but not recorded: the account's analytics id goes with it.
 * `DemoPairClaimed` (a dev-stage demo partner) stays in pair history, out of the funnel. */
export const ServerEventName = Schema.Literals([
  "InviteCreated",
  "PairClaimed",
  "DemoPairClaimed",
  "NoteSent",
  "AccountDeleted",
  /** A pair ended. detail: a `PairEndReason`. Counted for the one who ended it, or for the
   * partner when the one who ended it deleted their account (their counts go with it). */
  "PairDissolved",
  /** The same moment, for the partner who was left. detail: a `PairEndReason`. */
  "PartnerLeft",
  /** The partner reacted to a note. detail: the reaction (`heart`). Taking one back is not. */
  "NoteReacted",
  /** Two ♥ on one card in Pick tonight, for the partner whose swipe made it. */
  "PickTonightMatched",
  /** A round the pair room keeps began. detail: a `GameKind`. */
  "GameStarted",
  /** A round ended, or a care game was played. detail: a `GameKind`. Never a score. */
  "GameFinished",
]);
export type ServerEventName = typeof ServerEventName.Type;

/**
 * The app's names the server records itself now. A build that still reports one has it dropped,
 * so nothing counts twice.
 */
export const serverRecordedClientEvents: ReadonlySet<ClientEventName> = new Set([
  "PickTonightMatched",
]);

/**
 * `GameStarted` and `GameFinished`'s detail. The care games and cooking are the app's `MiniGame`
 * ids in `GamePlayed`; `draw-guess` and `who-knows` the room's own rounds; the rest a
 * `PairGameKind`.
 */
export const gameKinds = [
  "feed",
  "water",
  "laser",
  "brush",
  "cook",
  "draw-guess",
  "who-knows",
  "sudoku",
  "shelf",
  "keys",
  "checkers",
  "kitchen",
] as const;
export type GameKind = (typeof gameKinds)[number];

export const isGameKind = (game: string): game is GameKind =>
  (gameKinds as ReadonlyArray<string>).includes(game);

export const PairEndReason = Schema.Literals(["unpaired", "blocked", "account-deleted"]);
export type PairEndReason = typeof PairEndReason.Type;

/** The detail the server records for `InviteLinkOpened` when the link's web page is served. */
export const inviteLinkWebDetail = "web";

export const MetricEventName = Schema.Union([ClientEventName, ServerEventName]);
export type MetricEventName = typeof MetricEventName.Type;
