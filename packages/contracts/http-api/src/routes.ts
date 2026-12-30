import type { InviteCode } from "@billet/contracts-domain/ids";

/** The Worker registers a handler per entry and a test calls each; clients build from it too. */
export interface Route {
  readonly method: "GET" | "POST" | "PUT" | "DELETE";
  readonly path: `/${string}`;
}

const route = <const P extends `/${string}`>(method: Route["method"], path: P) => ({
  method,
  path,
});

export const routes = {
  authChallenge: route("POST", "/v1/auth/challenge"),
  /** Signs in with the account key, opening the account the first time. */
  authAnonymous: route("POST", "/v1/auth/anonymous"),
  /** Signs in to the account linked to this Apple ID, or opens one linked to it. */
  authApple: route("POST", "/v1/auth/apple"),
  /** Links the caller's account to an Apple ID, keeping the user, pair, cat and notes. */
  authAppleLink: route("POST", "/v1/auth/apple/link"),
  authSignOut: route("POST", "/v1/auth/sign-out"),
  getAccount: route("GET", "/v1/account"),
  /** Deletes the caller's account and everything it owns, and ends their pair. */
  deleteAccount: route("DELETE", "/v1/account"),
  registerPushToken: route("PUT", "/v1/devices/current/push-token"),
  /** Takes back the caller's token of `:kind`, a `PushTokenKind`; 204 whether or not it was there. */
  forgetPushToken: route("DELETE", "/v1/devices/current/push-token/:kind"),
  createInvite: route("POST", "/v1/invites"),
  claimInvite: route("POST", "/v1/invites/claim"),
  /** Pairs the caller with the App Review partner; answers as `claimInvite` does. */
  claimReviewCode: route("POST", "/v1/review/claim"),
  unpair: route("DELETE", "/v1/pair"),
  /** Unpairs the caller and keeps the two from pairing again. 404 while there is no partner. */
  blockPartner: route("POST", "/v1/pair/block"),
  /** The people the caller blocked, newest first. */
  listBlocked: route("GET", "/v1/blocks"),
  /** Lets the caller and `:userId` pair again. 204 whether or not there was a block. */
  unblock: route("DELETE", "/v1/blocks/:userId"),
  /** Reports the caller's partner to the team. 404 while there is no partner. */
  reportPartner: route("POST", "/v1/pair/report"),
  /** The caller's pair and both members. 404 while the caller has no partner. */
  getPair: route("GET", "/v1/pair"),
  /** Sets or forgets the caller's display name, which the partner reads in `getPair`. */
  setDisplayName: route("PUT", "/v1/me"),
  /** Either partner sets the day the pair counts its days together from. */
  setTogetherSince: route("PUT", "/v1/pair/together-since"),
  setMood: route("PUT", "/v1/mood"),
  /** The pair's love streak. 404 while the caller has no partner. */
  getStreak: route("GET", "/v1/streak"),
  recordStreakDay: route("POST", "/v1/streak/days"),
  /** Brings back the pair's streak after one missed day. 409 when it can't be. */
  restoreStreak: route("POST", "/v1/streak/restore"),
  uploadImage: route("POST", "/v1/media"),
  /** A media key has slashes in it, so it is the rest of the path: see `mediaPath`. */
  downloadImage: route("GET", "/v1/media/*"),
  /** The app reports a few named events about itself: see `ClientEventName`. */
  reportEvents: route("POST", "/v1/events"),
  /** An install's first launch, anonymous and before any account: see `InstallReport`. */
  reportInstall: route("POST", "/v1/installs"),
  /** The site's counts, sent by its server, never by a browser: see `ReportWebEventsRequest`. */
  reportWebEvents: route("POST", "/v1/web/events"),
  getFlags: route("GET", "/v1/flags"),
  /** Maintenance, the minimum build and a notice. No session; answered without the database. */
  getStatus: route("GET", "/v1/status"),
  /** Every date idea. No session; the same for everyone, so cached: see `DateCatalogResponse`. */
  getDateCatalog: route("GET", "/v1/dates/catalog"),
  /** The shop's active items. No session; cached with the catalog's version as ETag. */
  getShopCatalog: route("GET", "/v1/shop/catalog"),
  /** A shop item's uploaded picture, `key` as in `ShopPictureKey`. Immutable once served. */
  getShopArt: route("GET", "/v1/shop/art/*"),
  /** The onboarding questions: see `OnboardingResponse`. Any session, anonymous included. */
  getOnboarding: route("GET", "/v1/onboarding"),
  /** Stores one step's answer or skip, once per account and step. */
  saveOnboardingAnswer: route("POST", "/v1/onboarding/answers"),
  sendNote: route("POST", "/v1/notes"),
  listNotes: route("GET", "/v1/notes"),
  /** Sets or takes back the caller's reaction to one of the partner's photos. */
  react: route("PUT", "/v1/reactions"),
  /** Every reaction change after `after`, oldest first. */
  listReactions: route("GET", "/v1/reactions"),
  /** The couple's cat: its profile, temper and needs now. See docs/cat-state.md. */
  getCat: route("GET", "/v1/cat"),
  /** Adopts the cat the first time, then renames it or changes its look. */
  saveCat: route("PUT", "/v1/cat"),
  /** The cat's journal after `after`, oldest first. */
  listCatJournal: route("GET", "/v1/cat/journal"),
  /** Appends one thing the caller did for the cat, once per `id`. */
  recordCatEvent: route("POST", "/v1/cat/events"),
  /** Turns the cat's nudges to the caller on or off. 404 while the caller has no partner. */
  setCatNudges: route("PUT", "/v1/cat/nudges"),
  /** The pair's recent activity, newest first, for the Inbox. See docs/activity.md. */
  listActivity: route("GET", "/v1/activity"),
  /** Marks the caller's activity read up to a cursor, and answers their unread count. */
  markActivityRead: route("POST", "/v1/activity/read"),
  /** Every ink colour the shop sells, and the ones the pair owns. */
  listInks: route("GET", "/v1/inks"),
  getCoins: route("GET", "/v1/coins"),
  buyItem: route("POST", "/v1/shop/buy"),
  /** The pair's balance, inks, room pieces and wishlist. */
  getShop: route("GET", "/v1/shop"),
  /** Buys one offer (an ink, a piece, a set or a treat) with the pair's coins. */
  placeOrder: route("POST", "/v1/shop/orders"),
  setWish: route("PUT", "/v1/shop/wishlist"),
  /** Stands a piece in the room, moves it or puts it back in the closet; each id applies once. */
  changeLayout: route("POST", "/v1/shop/layout"),
  /** Opens the pair's free gift of the local day, once a day for the pair. */
  openGift: route("POST", "/v1/shop/gift"),
  /** Collects a complete collection's coin bonus, once. */
  claimBonus: route("POST", "/v1/shop/bonus"),
  /** Pays something the couple did in the app, once per ref and within the day's caps. */
  earnCoins: route("POST", "/v1/coins/earn"),
  /** The pair's gift wishes, the caller's own gift plans and both partners' "What I love". */
  getGifts: route("GET", "/v1/gifts"),
  saveGiftWish: route("PUT", "/v1/gifts/wishes"),
  deleteGiftWish: route("DELETE", "/v1/gifts/wishes"),
  /** Plans, moves on or lets go the caller's secret plan for one of the partner's wishes. */
  setGiftPlan: route("PUT", "/v1/gifts/plans"),
  /** The owner says a wish arrived, or takes that back. */
  markGiftReceived: route("PUT", "/v1/gifts/received"),
  saveLoves: route("PUT", "/v1/gifts/loves"),
  getLists: route("GET", "/v1/lists"),
  /** One change to the pair's lists; answers the lists after it. */
  changeList: route("POST", "/v1/lists"),
  /** Films and shows on TMDB matching `q`, for adding one to a list. */
  searchTitles: route("GET", "/v1/titles/search"),
  /** One film (`movie`) or show (`tv`) with where to watch it: see `titlePath`. */
  getTitle: route("GET", "/v1/titles/:kind/:tmdb"),
  /** Films and shows like the ones in `ids` (`movie:329865,tv:95396`), for Pick tonight's deck. */
  titleRecommendations: route("GET", "/v1/titles/recommendations"),
  /** The pair's Pick tonight session as the caller sees it: see `PickTonightResponse`. */
  getPickTonight: route("GET", "/v1/pick-tonight"),
  /** One Pick tonight swipe; answers the session after it, with the match it made. */
  swipePickTonight: route("POST", "/v1/pick-tonight/swipes"),
  /** What the pair's cat knows and each partner's last routine: see `SchoolResponse`. */
  getSchool: route("GET", "/v1/school"),
  /** One lesson passed; answers the school after it. */
  teachTrick: route("POST", "/v1/school/lessons"),
  /** The caller's routine, replacing their last; answers the school after it. */
  sendRoutine: route("POST", "/v1/school/routines"),
  /** The pair's story marks as the caller sees them: see `StoryResponse`. */
  getStory: route("GET", "/v1/story"),
  /** One story mark; answers the marks after it. */
  markStory: route("POST", "/v1/story/marks"),
  /** The current round of each pair game: see `PairGamesResponse`. */
  getPairGames: route("GET", "/v1/pair-games"),
  /** One move in a pair game; answers the game's current round after it. */
  movePairGame: route("POST", "/v1/pair-games/moves"),
  /** The Plus games of the chest with their access for the pair: see `PlayResponse`. */
  getPlay: route("GET", "/v1/play"),
  /** Today's Who knows who round as the caller sees it: see `GuessResponse`. */
  getGuess: route("GET", "/v1/guess"),
  /** Locks one of the caller's answers in today's round; answers the round after it. */
  answerGuess: route("POST", "/v1/guess/answers"),
  /** Every Who knows who question. No session; cached like the date catalog. */
  getGuessCatalog: route("GET", "/v1/guess/catalog"),
  getRiddles: route("GET", "/v1/riddles"),
  sendRiddle: route("POST", "/v1/riddles"),
  /** One try at the partner's riddle: see `riddlePath` and `GuessRiddleResponse`. */
  guessRiddle: route("POST", "/v1/riddles/:id/guess"),
  /** Asks Mochi for a hint on the partner's riddle; answers with the riddle. */
  hintRiddle: route("POST", "/v1/riddles/:id/hint"),
  /** Gives up on the partner's riddle, which shows the word; answers with the riddle. */
  giveUpRiddle: route("POST", "/v1/riddles/:id/give-up"),
  /** Credits a verified App Store transaction's coins to the caller's pair, once. */
  purchase: route("POST", "/v1/purchases"),
  /** The dev stage only: credits or takes back a pack with no App Store. Elsewhere a 404. */
  mockPurchase: route("POST", "/v1/purchases/mock"),
  /** Dev stage only, else 404: pairs a partnerless caller with a new bot; answers as `getPair`. */
  createDemoPartner: route("POST", "/v1/dev/demo-partner"),
  /** Dev stage only: whether the caller is paired with their bot. A 404 means no dev tools. */
  getDemoPartner: route("GET", "/v1/dev/demo-partner"),
  /** The dev stage only: unpairs the caller from their bot and deletes it. Elsewhere a 404. */
  removeDemoPartner: route("DELETE", "/v1/dev/demo-partner"),
  /** The pair's bought coins: the balance and every ledger entry. */
  getPurchases: route("GET", "/v1/purchases"),
  /** The pair's Ourio Plus and its parcels waiting to be opened. */
  getPlus: route("GET", "/v1/plus"),
  /** Binds a verified Plus subscription to the caller, who pays for the pair. */
  subscribePlus: route("POST", "/v1/plus/subscribe"),
  /** The dev stage only: what Apple would do to a Plus subscription. Elsewhere a 404. */
  mockPlus: route("POST", "/v1/plus/mock"),
  /** Opens a waiting parcel as one piece from the Shop, for no coins. */
  openParcel: route("POST", "/v1/plus/parcels/open"),
  /** App Store Server Notifications V2 (refunds and the like). Apple calls it; no session. */
  appStoreNotifications: route("POST", "/v1/appstore/notifications"),
  /** The quiz's packs with both partners' progress (`QuizCatalogResponse`). 404 while closed. */
  getQuiz: route("GET", "/v1/quiz"),
  /** `/v1/quiz/packs/<slug>`: a pack, my answers, side by side and the reading. */
  getQuizPack: route("GET", "/v1/quiz/packs/*"),
  saveQuizAnswers: route("POST", "/v1/quiz/answers"),
  /** "Answer again": clears both partners' answers to a pack. */
  restartQuiz: route("POST", "/v1/quiz/restart"),
  deleteQuizAnswers: route("POST", "/v1/quiz/answers/delete"),
  /** The pair's last complete week (`WeeklyRecapResponse`). 404 while closed. */
  getRecap: route("GET", "/v1/recap"),
} as const satisfies Record<string, Route>;

/** Outside `/v1/`, as iOS opens it from a browser: a universal link, or a page with the code. */
export const inviteLinkPrefix = "/i/";
export const inviteLinkPath = (code: InviteCode): `/i/${string}` => `${inviteLinkPrefix}${code}`;
/**
 * The web checkout's claim link (docs/web-flows.md#how-a-web-buyer-gets-plus-in-the-app): the
 * success page copies it before the App Store, so the app's first launch finds the code. Opened in
 * a browser it only leads to the App Store; it is no Universal Link.
 */
export const claimLinkPrefix = "/c/";

export const mediaPath = (key: string): string => routes.downloadImage.path.replace("*", key);

export const titlePath = (kind: "movie" | "tv", tmdb: number): string =>
  routes.getTitle.path.replace(":kind", kind).replace(":tmdb", String(tmdb));

export const riddlePath = (route: Route, id: string): string => route.path.replace(":id", id);

/** How a caller proves who it is, on every route except the sign-in ones. */
export const authorizationHeader = "authorization";
export const bearerPrefix = "Bearer ";

/**
 * Optional and never personal; bad values read as `unknown`. E.g. `1.2.0+14`, `iOS 26.1`.
 */
export const clientHeaders = {
  appVersion: "x-billet-app-version",
  os: "x-billet-os",
} as const;

/**
 * Dev only, purchase/coin routes, no bearer: ledger `demo:<code>`, code `[A-Za-z0-9_-]{1,64}`.
 */
export const demoRoomHeader = "x-billet-demo-room";
