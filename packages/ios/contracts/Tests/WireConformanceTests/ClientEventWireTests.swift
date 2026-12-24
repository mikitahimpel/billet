import Foundation
import Testing

@testable import Wire

@Suite struct ClientEventWireTests {
  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(json.utf8))
  }

  private func expectRejected<T: Decodable>(_ type: T.Type, _ json: String) {
    #expect(throws: DecodingError.self) { try decode(type, json) }
  }

  // MARK: both forms

  @Test func theDetailedGoldenHoldsBothForms() throws {
    let url = fixturesDirectory.appending(path: "ReportEventsRequest/detailed.json")
    let request = try JSONDecoder().decode(ReportEventsRequest.self, from: Data(contentsOf: url))
    #expect(
      request.clientEvents == [
        ClientEvent(.appOpened), ClientEvent(.catChosen, detail: "marmalade"),
        ClientEvent(.noteOpened, detail: "widget"),
        ClientEvent(.shopItemBought, detail: "fairy-lights", value: 40), ClientEvent(.catPetted),
      ])
    #expect(request.events.first == .event(ClientEvent(.appOpened)))
    #expect(request.events.last == .name(.catPetted))
  }

  @Test func theIdentifiedGoldenCarriesEachEventsID() throws {
    let url = fixturesDirectory.appending(path: "ReportEventsRequest/identified.json")
    let request = try JSONDecoder().decode(ReportEventsRequest.self, from: Data(contentsOf: url))
    let first = try #require(UUID(uuidString: "1B4E28BA-2FA1-41D2-883F-0016D3CCA427"))
    let second = try #require(UUID(uuidString: "2C5F39CB-3AB2-42E3-994A-1127E4DDB538"))
    #expect(
      request.clientEvents == [
        ClientEvent(.catCalled).identified(first),
        ClientEvent(.streakMilestoneSeen, detail: "ember").identified(second),
      ])
  }

  @Test func anEventSendsItsIDWhenItHasOne() throws {
    let id = try #require(UUID(uuidString: "1B4E28BA-2FA1-41D2-883F-0016D3CCA427"))
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let request = ReportEventsRequest(events: [ClientEvent(.catCalled).identified(id)])
    #expect(
      String(decoding: try encoder.encode(request), as: UTF8.self)
        == #"{"events":[{"id":"1B4E28BA-2FA1-41D2-883F-0016D3CCA427","name":"CatCalled"}]}"#)
  }

  @Test func anIDThatIsNotAUUIDIsRejected() {
    expectRejected(ReportEventsRequest.self, #"{"events":[{"id":"ana","name":"CatCalled"}]}"#)
  }

  @Test func aBareNameMeansTheSameAsAnObjectWithoutADetail() throws {
    let bare = try decode(ReportEventsRequest.self, #"{"events":["AppOpened"]}"#)
    let object = try decode(ReportEventsRequest.self, #"{"events":[{"name":"AppOpened"}]}"#)
    #expect(bare.clientEvents == object.clientEvents)
  }

  @Test func thisBuildSendsObjects() throws {
    let request = ReportEventsRequest(events: [
      ClientEvent(.appOpened), ClientEvent(.catFed, detail: "treat"),
    ])
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    #expect(
      String(decoding: try encoder.encode(request), as: UTF8.self)
        == #"{"events":[{"name":"AppOpened"},{"detail":"treat","name":"CatFed"}]}"#)
  }

  @Test func theAnalyticsSwitchDecodesAndIsOnWhenAbsent() throws {
    let url = fixturesDirectory.appending(path: "StatusResponse/analytics-off.json")
    let status = try JSONDecoder().decode(StatusResponse.self, from: Data(contentsOf: url)).status
    #expect(status.analytics == AnalyticsStatus(enabled: false))
    #expect(!status.analyticsEnabled)
    #expect(AppStatus.normal.analyticsEnabled)
    let on = try decode(
      AppStatus.self, #"{"maintenance":{"active":false},"analytics":{"enabled":true}}"#)
    #expect(on.analyticsEnabled)
  }

  // MARK: rules

  @Test(arguments: [
    #"{"name":"AppOpened","detail":"x"}"#,
    #"{"name":"CatFed"}"#,
    #"{"name":"CatFed","detail":"cake"}"#,
    #"{"name":"TrickDone"}"#,
    #"{"name":"NoteOpened","detail":"push"}"#,
    #"{"name":"CatChosen","detail":"9lives"}"#,
    #"{"name":"CatChosen","detail":"grey_tabby"}"#,
    #"{"name":"CatChosen","detail":"a.b"}"#,
    #"{"name":"CatChosen","detail":""}"#,
    #"{"name":"CatChosen","detail":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}"#,
    #"{"name":"ShopItemViewed","detail":"fish","value":3}"#,
    #"{"name":"ShopItemBought","detail":"fish","value":-1}"#,
    #"{"name":"ShopItemBought","detail":"fish","value":100001}"#,
    #"{"name":"ShopItemBought","detail":"fish","value":1.5}"#,
    #"{"name":"NoteSent"}"#,
    #"{"name":"NoteReacted","detail":"heart"}"#,
    #"{"name":"WidgetAdded"}"#,
    #"{"name":"InviteShared","detail":"whatsapp"}"#,
    #"{"name":"InviteLinkOpened","detail":"web"}"#,
    #"{"name":"PurchaseFailed","detail":"card-declined"}"#,
    #"{"name":"PushOpened"}"#,
  ])
  func anEventThatBreaksItsRuleIsRejected(_ event: String) {
    expectRejected(ReportEventsRequest.self, #"{"events":[\#(event)]}"#)
  }

  @Test(arguments: [
    #"{"name":"WidgetAdded","detail":"system-small"}"#,
    #"{"name":"WidgetRemoved","detail":"accessory-circular"}"#,
    #"{"name":"InviteShared","detail":"messages"}"#,
    #"{"name":"InviteLinkOpened","detail":"after-install"}"#,
    #"{"name":"PushReceived","detail":"note"}"#,
    #"{"name":"PurchaseFailed","detail":"pending"}"#,
    #"{"name":"CatPlayed"}"#,
    #"{"name":"CatChosen","detail":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}"#,
    #"{"name":"ShopItemBought","detail":"fish","value":0}"#,
    #"{"name":"ShopItemBought","detail":"fish","value":100000}"#,
    #"{"name":"SignInPromptAnswered","detail":"accepted"}"#,
  ])
  func anEventThatKeepsItsRuleIsAccepted(_ event: String) throws {
    _ = try decode(ReportEventsRequest.self, #"{"events":[\#(event)]}"#)
  }

  @Test func aModuleEventDecodesOnlyWhereTheDecoderListsIt() throws {
    let started = EventName("ExampleStarted", rule: ClientEventRule(detail: .id, required: true))
    let json = Data(#"{"name":"ExampleStarted","detail":"dinners"}"#.utf8)

    #expect(throws: DecodingError.self) { try JSONDecoder().decode(ClientEvent.self, from: json) }

    let decoder = JSONDecoder()
    decoder.userInfo[EventName.moduleEventsKey] = [started]
    let event = try decoder.decode(ClientEvent.self, from: json)
    #expect(event == ClientEvent(started, detail: "dinners"))
    #expect(event.coreName == nil)
    #expect(ClientEvent(.catPetted).coreName == .catPetted)
    #expect(ClientEvent(started).problem == "ExampleStarted needs a detail")

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    #expect(
      String(decoding: try encoder.encode(event), as: UTF8.self)
        == #"{"detail":"dinners","name":"ExampleStarted"}"#)
  }

  @Test(
    arguments: [
      ("Pet_Pose.v2", "Pet-Pose-v2"), ("LatestNote", "LatestNote"), ("2up", nil),
      ("", nil), (String(repeating: "a", count: 50), String(repeating: "a", count: 40)),
    ] as [(String, String?)])
  func aRawIDIsMadeADetailTheSameWayEachTime(_ raw: String, _ detail: String?) {
    #expect(ClientEvent.detail(from: raw) == detail)
  }

  // MARK: the contract

  // The app's enum mirrors the core events; a feature module's events are its own
  // (packages/contracts/domain/src/feature-modules.ts).
  static func contract() throws -> (names: [String], rules: [String: ClientEventRule]) {
    let file = fixturesDirectory.deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "domain/src/metrics.ts")
    let source = try String(contentsOf: file, encoding: .utf8)

    let namesStart = try #require(source.firstRange(of: "const coreClientEventNames")).upperBound
    let namesEnd = try #require(source[namesStart...].firstRange(of: "] as const;")).lowerBound
    let names = source[namesStart..<namesEnd]
      .split(separator: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.hasPrefix("/") && !$0.hasPrefix("*") }
      .compactMap { $0.firstMatch(of: #/^"([A-Za-z]+)",?$/#).map { String($0.1) } }

    let rulesStart = try #require(source.firstRange(of: "const coreClientEventRules")).upperBound
    let rulesBody = try #require(source[rulesStart...].firstRange(of: "\n};")).lowerBound
    var rules: [String: ClientEventRule] = [:]
    let entry = #/^\s*([A-Za-z]+):\s*\{(.*)\},?\s*$/#
    for line in source[rulesStart..<rulesBody].split(separator: "\n") {
      guard let match = line.firstMatch(of: entry) else { continue }
      let body = match.2
      let detail: ClientEventRule.Detail
      if body.contains(#"detail: "none""#) {
        detail = .none
      } else if body.contains(#"detail: "id""#) {
        detail = .id
      } else if let named = body.firstMatch(of: #/detail:\s*([A-Za-z]+)\s*,/#) {
        detail = .oneOf(try Self.constantList(String(named.1), in: source))
      } else {
        let list = try #require(body.firstMatch(of: #/detail:\s*\[([^\]]*)\]/#)).1
        detail = .oneOf(list.matches(of: #/"([^"]+)"/#).map { String($0.1) })
      }
      rules[String(match.1)] = ClientEventRule(
        detail: detail, required: body.contains("required: true"),
        value: body.contains("value: true"))
    }
    return (names, rules)
  }

  /// The strings of `const <name> = [...] as const;`, a closed list too long for one line.
  static func constantList(_ name: String, in source: String) throws -> [String] {
    let start = try #require(source.firstRange(of: "const \(name) = [")).upperBound
    let end = try #require(source[start...].firstRange(of: "]")).lowerBound
    return source[start..<end].matches(of: #/"([^"]+)"/#).map { String($0.1) }
  }

  @Test func theNamesAreTheContracts() throws {
    let names = try Self.contract().names
    #expect(names.count >= 26)
    #expect(names == ClientEventName.allCases.map(\.rawValue))
  }

  @Test func theContractHasARuleForEveryName() throws {
    #expect(Set(try Self.contract().rules.keys) == Set(ClientEventName.allCases.map(\.rawValue)))
  }

  @Test(arguments: ClientEventName.allCases)
  func eachRuleIsTheContracts(_ name: ClientEventName) throws {
    #expect(try Self.contract().rules[name.rawValue] == name.rule)
  }

  @Test func theShareSheetsActivityNamesTheInviteChannel() {
    #expect(InviteChannel(activityType: "com.apple.UIKit.activity.Message") == .messages)
    #expect(InviteChannel(activityType: "com.apple.UIKit.activity.CopyToPasteboard") == .copy)
    #expect(InviteChannel(activityType: "net.whatsapp.WhatsApp.ShareExtension") == .other)
    #expect(InviteChannel(activityType: nil) == .other)
  }
}
