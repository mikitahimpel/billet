import Foundation
import Testing

@testable import Transport

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// Reads the contracts' route table, so a route changed there fails here.
@Suite struct RoutesContractTests {
  /// `name: route("METHOD", "/path")` lines of `routes.ts`, by name.
  static func contractRoutes() throws -> [String: Route] {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "packages/contracts/http-api/src/routes.ts")
    let source = try String(contentsOf: file, encoding: .utf8)
    let pattern = #/(\w+): route\("(GET|POST|PUT|DELETE)", "([^"]+)"\)/#
    var result: [String: Route] = [:]
    for match in source.matches(of: pattern) {
      let method = try #require(HTTPMethod(rawValue: String(match.2)))
      result[String(match.1)] = Route(method, String(match.3))
    }
    return result
  }

  @Test func everyContractRouteIsMirrored() throws {
    let contract = try Self.contractRoutes()
    let mirrored: [String: Route] = [
      "authChallenge": Routes.authChallenge,
      "authAnonymous": Routes.authAnonymous,
      "authApple": Routes.authApple,
      "authAppleLink": Routes.authAppleLink,
      "getAccount": Routes.getAccount,
      "deleteAccount": Routes.deleteAccount,
      "authSignOut": Routes.authSignOut,
      "registerPushToken": Routes.registerPushToken,
      "forgetPushToken": Routes.forgetPushToken,
      "createInvite": Routes.createInvite,
      "claimInvite": Routes.claimInvite,
      "claimReviewCode": Routes.claimReviewCode,
      "unpair": Routes.unpair,
      "blockPartner": Routes.blockPartner,
      "listBlocked": Routes.listBlocked,
      "unblock": Routes.unblock,
      "reportPartner": Routes.reportPartner,
      "getPair": Routes.getPair,
      "setMood": Routes.setMood,
      "setDisplayName": Routes.setDisplayName,
      "setTogetherSince": Routes.setTogetherSince,
      "setCatNudges": Routes.setCatNudges,
      "getStreak": Routes.getStreak,
      "recordStreakDay": Routes.recordStreakDay,
      "restoreStreak": Routes.restoreStreak,
      "uploadImage": Routes.uploadImage,
      "downloadImage": Route(.get, Routes.downloadImagePrefix + "*"),
      "sendNote": Routes.sendNote,
      "getOnboarding": Routes.getOnboarding,
      "saveOnboardingAnswer": Routes.saveOnboardingAnswer,
      "listNotes": Routes.listNotes,
      "listInks": Routes.listInks,
      "getCoins": Routes.getCoins,
      "buyItem": Routes.buyItem,
      "getShop": Routes.getShop,
      "placeOrder": Routes.placeOrder,
      "setWish": Routes.setWish,
      "changeLayout": Routes.changeLayout,
      "openGift": Routes.openGift,
      "claimBonus": Routes.claimBonus,
      "earnCoins": Routes.earnCoins,
      "getGifts": Routes.getGifts,
      "saveGiftWish": Routes.saveGiftWish,
      "deleteGiftWish": Routes.deleteGiftWish,
      "setGiftPlan": Routes.setGiftPlan,
      "markGiftReceived": Routes.markGiftReceived,
      "saveLoves": Routes.saveLoves,
      "getLists": Routes.getLists,
      "changeList": Routes.changeList,
      "searchTitles": Routes.searchTitles,
      "getTitle": Routes.getTitle,
      "titleRecommendations": Routes.titleRecommendations,
      "getPickTonight": Routes.getPickTonight,
      "swipePickTonight": Routes.swipePickTonight,
      "getSchool": Routes.getSchool,
      "teachTrick": Routes.teachTrick,
      "sendRoutine": Routes.sendRoutine,
      "getStory": Routes.getStory,
      "markStory": Routes.markStory,
      "getPairGames": Routes.getPairGames,
      "movePairGame": Routes.movePairGame,
      "getPlay": Routes.getPlay,
      "getGuess": Routes.getGuess,
      "answerGuess": Routes.answerGuess,
      "getGuessCatalog": Routes.getGuessCatalog,
      "getRiddles": Routes.getRiddles,
      "sendRiddle": Routes.sendRiddle,
      "guessRiddle": Routes.guessRiddle,
      "hintRiddle": Routes.hintRiddle,
      "giveUpRiddle": Routes.giveUpRiddle,
      "getFlags": Routes.getFlags,
      "getStatus": Routes.getStatus,
      "getDateCatalog": Routes.getDateCatalog,
      "getShopCatalog": Routes.getShopCatalog,
      "getShopArt": Routes.getShopArt,
      "getCat": Routes.getCat,
      "saveCat": Routes.saveCat,
      "listCatJournal": Routes.listCatJournal,
      "react": Routes.react,
      "listReactions": Routes.listReactions,
      "recordCatEvent": Routes.recordCatEvent,
      "listActivity": Routes.listActivity,
      "markActivityRead": Routes.markActivityRead,
      "reportEvents": Routes.reportEvents,
      "reportInstall": Routes.reportInstall,
      "purchase": Routes.purchase,
      "mockPurchase": Routes.mockPurchase,
      "createDemoPartner": Routes.createDemoPartner,
      "getDemoPartner": Routes.getDemoPartner,
      "removeDemoPartner": Routes.removeDemoPartner,
      "getPurchases": Routes.getPurchases,
      "getPlus": Routes.getPlus,
      "subscribePlus": Routes.subscribePlus,
      "mockPlus": Routes.mockPlus,
      "openParcel": Routes.openParcel,
      "appStoreNotifications": Routes.appStoreNotifications,
      "getQuiz": Routes.getQuiz,
      "getQuizPack": Route(.get, Routes.quizPackPrefix + "*"),
      "saveQuizAnswers": Routes.saveQuizAnswers,
      "restartQuiz": Routes.restartQuiz,
      "deleteQuizAnswers": Routes.deleteQuizAnswers,
      "getRecap": Routes.getRecap,
    ]
    #expect(contract == mirrored)
  }

  @Test func theSocketRouteMatchesTheContract() throws {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "packages/contracts/realtime/src/socket-route.ts")
    let source = try String(contentsOf: file, encoding: .utf8)
    #expect(source.contains(#"{ method: "GET", path: "\#(Routes.socket.path)" }"#))
  }

  @Test func theAuthorizationHeaderMatchesTheContract() throws {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "packages/contracts/http-api/src/routes.ts")
    let source = try String(contentsOf: file, encoding: .utf8)
    #expect(
      source.contains(#"authorizationHeader = "\#(Routes.authorizationHeader.lowercased())""#))
    #expect(source.contains(#"bearerPrefix = "\#(Routes.bearerPrefix)""#))
  }

  @Test func theClientHeadersMatchTheContract() throws {
    let file = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
      .appending(path: "packages/contracts/http-api/src/routes.ts")
    let source = try String(contentsOf: file, encoding: .utf8)
    #expect(source.contains(#"appVersion: "\#(Routes.appVersionHeader.lowercased())""#))
    #expect(source.contains(#"os: "\#(Routes.osHeader.lowercased())""#))
    #expect(source.contains(#"demoRoomHeader = "\#(Routes.demoRoomHeader.lowercased())""#))
  }

  @Test func theSocketRequestIsSignedAndSecure() throws {
    let base = try #require(URL(string: "https://api.example"))
    let request = try #require(URLRequest.socket(baseURL: base, token: "t"))
    #expect(request.url?.absoluteString == "wss://api.example/v1/socket")
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer t")
    #expect(URLRequest.socket(baseURL: URL(fileURLWithPath: "/x"), token: "t") == nil)
  }
}
