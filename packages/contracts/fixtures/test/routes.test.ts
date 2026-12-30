import { expect, it } from "vitest";
import { featureContracts, moduleRoutesOf } from "@billet/contracts-domain/feature-modules";
import { routes } from "@billet/contracts-http-api/routes";
import { socketRoute } from "@billet/contracts-realtime/socket-route";

// Clients copy these. Changing a route means changing this snapshot on purpose, and then the
// iOS client with it.
it("pins the routes that clients call", () => {
  expect({ ...routes, socket: socketRoute }).toMatchInlineSnapshot(`
    {
      "answerGuess": {
        "method": "POST",
        "path": "/v1/guess/answers",
      },
      "appStoreNotifications": {
        "method": "POST",
        "path": "/v1/appstore/notifications",
      },
      "authAnonymous": {
        "method": "POST",
        "path": "/v1/auth/anonymous",
      },
      "authApple": {
        "method": "POST",
        "path": "/v1/auth/apple",
      },
      "authAppleLink": {
        "method": "POST",
        "path": "/v1/auth/apple/link",
      },
      "authChallenge": {
        "method": "POST",
        "path": "/v1/auth/challenge",
      },
      "authSignOut": {
        "method": "POST",
        "path": "/v1/auth/sign-out",
      },
      "blockPartner": {
        "method": "POST",
        "path": "/v1/pair/block",
      },
      "buyItem": {
        "method": "POST",
        "path": "/v1/shop/buy",
      },
      "changeLayout": {
        "method": "POST",
        "path": "/v1/shop/layout",
      },
      "changeList": {
        "method": "POST",
        "path": "/v1/lists",
      },
      "claimBonus": {
        "method": "POST",
        "path": "/v1/shop/bonus",
      },
      "claimInvite": {
        "method": "POST",
        "path": "/v1/invites/claim",
      },
      "claimReviewCode": {
        "method": "POST",
        "path": "/v1/review/claim",
      },
      "createDemoPartner": {
        "method": "POST",
        "path": "/v1/dev/demo-partner",
      },
      "createInvite": {
        "method": "POST",
        "path": "/v1/invites",
      },
      "deleteAccount": {
        "method": "DELETE",
        "path": "/v1/account",
      },
      "deleteGiftWish": {
        "method": "DELETE",
        "path": "/v1/gifts/wishes",
      },
      "deleteQuizAnswers": {
        "method": "POST",
        "path": "/v1/quiz/answers/delete",
      },
      "downloadImage": {
        "method": "GET",
        "path": "/v1/media/*",
      },
      "earnCoins": {
        "method": "POST",
        "path": "/v1/coins/earn",
      },
      "forgetPushToken": {
        "method": "DELETE",
        "path": "/v1/devices/current/push-token/:kind",
      },
      "getAccount": {
        "method": "GET",
        "path": "/v1/account",
      },
      "getCat": {
        "method": "GET",
        "path": "/v1/cat",
      },
      "getCoins": {
        "method": "GET",
        "path": "/v1/coins",
      },
      "getDateCatalog": {
        "method": "GET",
        "path": "/v1/dates/catalog",
      },
      "getDemoPartner": {
        "method": "GET",
        "path": "/v1/dev/demo-partner",
      },
      "getFlags": {
        "method": "GET",
        "path": "/v1/flags",
      },
      "getGifts": {
        "method": "GET",
        "path": "/v1/gifts",
      },
      "getGuess": {
        "method": "GET",
        "path": "/v1/guess",
      },
      "getGuessCatalog": {
        "method": "GET",
        "path": "/v1/guess/catalog",
      },
      "getLists": {
        "method": "GET",
        "path": "/v1/lists",
      },
      "getOnboarding": {
        "method": "GET",
        "path": "/v1/onboarding",
      },
      "getPair": {
        "method": "GET",
        "path": "/v1/pair",
      },
      "getPairGames": {
        "method": "GET",
        "path": "/v1/pair-games",
      },
      "getPickTonight": {
        "method": "GET",
        "path": "/v1/pick-tonight",
      },
      "getPlay": {
        "method": "GET",
        "path": "/v1/play",
      },
      "getPlus": {
        "method": "GET",
        "path": "/v1/plus",
      },
      "getPurchases": {
        "method": "GET",
        "path": "/v1/purchases",
      },
      "getQuiz": {
        "method": "GET",
        "path": "/v1/quiz",
      },
      "getQuizPack": {
        "method": "GET",
        "path": "/v1/quiz/packs/*",
      },
      "getRecap": {
        "method": "GET",
        "path": "/v1/recap",
      },
      "getRiddles": {
        "method": "GET",
        "path": "/v1/riddles",
      },
      "getSchool": {
        "method": "GET",
        "path": "/v1/school",
      },
      "getShop": {
        "method": "GET",
        "path": "/v1/shop",
      },
      "getShopArt": {
        "method": "GET",
        "path": "/v1/shop/art/*",
      },
      "getShopCatalog": {
        "method": "GET",
        "path": "/v1/shop/catalog",
      },
      "getStatus": {
        "method": "GET",
        "path": "/v1/status",
      },
      "getStory": {
        "method": "GET",
        "path": "/v1/story",
      },
      "getStreak": {
        "method": "GET",
        "path": "/v1/streak",
      },
      "getTitle": {
        "method": "GET",
        "path": "/v1/titles/:kind/:tmdb",
      },
      "giveUpRiddle": {
        "method": "POST",
        "path": "/v1/riddles/:id/give-up",
      },
      "guessRiddle": {
        "method": "POST",
        "path": "/v1/riddles/:id/guess",
      },
      "hintRiddle": {
        "method": "POST",
        "path": "/v1/riddles/:id/hint",
      },
      "listActivity": {
        "method": "GET",
        "path": "/v1/activity",
      },
      "listBlocked": {
        "method": "GET",
        "path": "/v1/blocks",
      },
      "listCatJournal": {
        "method": "GET",
        "path": "/v1/cat/journal",
      },
      "listInks": {
        "method": "GET",
        "path": "/v1/inks",
      },
      "listNotes": {
        "method": "GET",
        "path": "/v1/notes",
      },
      "listReactions": {
        "method": "GET",
        "path": "/v1/reactions",
      },
      "markActivityRead": {
        "method": "POST",
        "path": "/v1/activity/read",
      },
      "markGiftReceived": {
        "method": "PUT",
        "path": "/v1/gifts/received",
      },
      "markStory": {
        "method": "POST",
        "path": "/v1/story/marks",
      },
      "mockPlus": {
        "method": "POST",
        "path": "/v1/plus/mock",
      },
      "mockPurchase": {
        "method": "POST",
        "path": "/v1/purchases/mock",
      },
      "movePairGame": {
        "method": "POST",
        "path": "/v1/pair-games/moves",
      },
      "openGift": {
        "method": "POST",
        "path": "/v1/shop/gift",
      },
      "openParcel": {
        "method": "POST",
        "path": "/v1/plus/parcels/open",
      },
      "placeOrder": {
        "method": "POST",
        "path": "/v1/shop/orders",
      },
      "purchase": {
        "method": "POST",
        "path": "/v1/purchases",
      },
      "react": {
        "method": "PUT",
        "path": "/v1/reactions",
      },
      "recordCatEvent": {
        "method": "POST",
        "path": "/v1/cat/events",
      },
      "recordStreakDay": {
        "method": "POST",
        "path": "/v1/streak/days",
      },
      "registerPushToken": {
        "method": "PUT",
        "path": "/v1/devices/current/push-token",
      },
      "removeDemoPartner": {
        "method": "DELETE",
        "path": "/v1/dev/demo-partner",
      },
      "reportEvents": {
        "method": "POST",
        "path": "/v1/events",
      },
      "reportInstall": {
        "method": "POST",
        "path": "/v1/installs",
      },
      "reportPartner": {
        "method": "POST",
        "path": "/v1/pair/report",
      },
      "restartQuiz": {
        "method": "POST",
        "path": "/v1/quiz/restart",
      },
      "restoreStreak": {
        "method": "POST",
        "path": "/v1/streak/restore",
      },
      "saveCat": {
        "method": "PUT",
        "path": "/v1/cat",
      },
      "saveGiftWish": {
        "method": "PUT",
        "path": "/v1/gifts/wishes",
      },
      "saveLoves": {
        "method": "PUT",
        "path": "/v1/gifts/loves",
      },
      "saveOnboardingAnswer": {
        "method": "POST",
        "path": "/v1/onboarding/answers",
      },
      "saveQuizAnswers": {
        "method": "POST",
        "path": "/v1/quiz/answers",
      },
      "searchTitles": {
        "method": "GET",
        "path": "/v1/titles/search",
      },
      "sendNote": {
        "method": "POST",
        "path": "/v1/notes",
      },
      "sendRiddle": {
        "method": "POST",
        "path": "/v1/riddles",
      },
      "sendRoutine": {
        "method": "POST",
        "path": "/v1/school/routines",
      },
      "setCatNudges": {
        "method": "PUT",
        "path": "/v1/cat/nudges",
      },
      "setDisplayName": {
        "method": "PUT",
        "path": "/v1/me",
      },
      "setGiftPlan": {
        "method": "PUT",
        "path": "/v1/gifts/plans",
      },
      "setMood": {
        "method": "PUT",
        "path": "/v1/mood",
      },
      "setTogetherSince": {
        "method": "PUT",
        "path": "/v1/pair/together-since",
      },
      "setWish": {
        "method": "PUT",
        "path": "/v1/shop/wishlist",
      },
      "socket": {
        "method": "GET",
        "path": "/v1/socket",
      },
      "subscribePlus": {
        "method": "POST",
        "path": "/v1/plus/subscribe",
      },
      "swipePickTonight": {
        "method": "POST",
        "path": "/v1/pick-tonight/swipes",
      },
      "teachTrick": {
        "method": "POST",
        "path": "/v1/school/lessons",
      },
      "titleRecommendations": {
        "method": "GET",
        "path": "/v1/titles/recommendations",
      },
      "unblock": {
        "method": "DELETE",
        "path": "/v1/blocks/:userId",
      },
      "unpair": {
        "method": "DELETE",
        "path": "/v1/pair",
      },
      "uploadImage": {
        "method": "POST",
        "path": "/v1/media",
      },
    }
  `);
});

// A feature module's routes live in its own contracts (docs/modules.md); pinned here the same way.
it("pins the feature modules' routes", () => {
  expect(moduleRoutesOf(featureContracts)).toMatchInlineSnapshot(`
    {
      "deleteOwnTheme": {
        "method": "POST",
        "path": "/v1/tiers/themes/delete",
      },
      "dropTierGame": {
        "method": "POST",
        "path": "/v1/tiers/drop",
      },
      "getTierGame": {
        "method": "GET",
        "path": "/v1/tiers/games/*",
      },
      "getTierLibrary": {
        "method": "GET",
        "path": "/v1/tiers/library",
      },
      "getTiers": {
        "method": "GET",
        "path": "/v1/tiers",
      },
      "saveOwnTheme": {
        "method": "POST",
        "path": "/v1/tiers/themes",
      },
      "saveTierList": {
        "method": "POST",
        "path": "/v1/tiers/lists",
      },
      "saveTogether": {
        "method": "POST",
        "path": "/v1/tiers/together",
      },
      "startTierGame": {
        "method": "POST",
        "path": "/v1/tiers/games",
      },
    }
  `);
});
