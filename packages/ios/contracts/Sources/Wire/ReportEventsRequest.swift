import Foundation

/// Events the app may report about itself. No note, image, text or time: the server stamps the
/// time and pair, and records `InviteCreated`, `PairClaimed`, `NoteSent`, `NoteReacted`,
/// `PairDissolved`, `PartnerLeft` and `AccountDeleted` itself, so those are refused if sent.
public enum ClientEventName: String, Codable, Hashable, Sendable, CaseIterable {
  /// At most one per launch.
  case appOpened = "AppOpened"
  /// The app left the front; the detail is a ``SessionLength``.
  case sessionEnded = "SessionEnded"
  /// A widget of a family appeared; the detail is the family in kebab case (`system-small`).
  case widgetAdded = "WidgetAdded"
  /// The last widget of a family went away.
  case widgetRemoved = "WidgetRemoved"
  /// A widget of a kind appeared; the detail is a ``WidgetKindDetail``.
  case widgetKindAdded = "WidgetKindAdded"
  /// The last widget of a kind went away.
  case widgetKindRemoved = "WidgetKindRemoved"
  case openingWatched = "OpeningWatched"
  case openingSkipped = "OpeningSkipped"

  case catPetted = "CatPetted"
  case catFed = "CatFed"
  case catPlayed = "CatPlayed"
  case catCalled = "CatCalled"
  case trickDone = "TrickDone"
  /// A lesson earned a star; the detail is the trick id.
  case trickTaught = "TrickTaught"
  case routineSent = "RoutineSent"
  case catChosen = "CatChosen"
  case temperamentShown = "TemperamentShown"

  case noteOpened = "NoteOpened"

  case decoratingOpened = "DecoratingOpened"
  case roomItemPlaced = "RoomItemPlaced"
  case roomItemMoved = "RoomItemMoved"
  case roomItemPutAway = "RoomItemPutAway"
  case roomCustomised = "RoomCustomised"
  case roomOpened = "RoomOpened"

  case shopOpened = "ShopOpened"
  case shopItemViewed = "ShopItemViewed"
  /// value: its price in stamps.
  case shopItemBought = "ShopItemBought"
  case shopOfferViewed = "ShopOfferViewed"
  /// value: its price in stamps.
  case shopBundleBought = "ShopBundleBought"
  /// value: the stamps given back.
  case shopPurchaseUndone = "ShopPurchaseUndone"
  /// value: stamps.
  case shopDailyGiftClaimed = "ShopDailyGiftClaimed"
  /// value: its price in stamps.
  case shopGiftSent = "ShopGiftSent"

  case streakOpened = "StreakOpened"
  case streakMilestoneSeen = "StreakMilestoneSeen"

  case widgetButtonTapped = "WidgetButtonTapped"

  /// One per session.
  case pickTonightOpened = "PickTonightOpened"
  case pickTonightMatched = "PickTonightMatched"
  case pickTonightPlanned = "PickTonightPlanned"

  case mouseHidden = "MouseHidden"
  case mouseFound = "MouseFound"

  case profileOpened = "ProfileOpened"
  case signInPromptShown = "SignInPromptShown"
  case signInPromptAnswered = "SignInPromptAnswered"

  case onboardingStepViewed = "OnboardingStepViewed"
  /// Never the answer itself.
  case onboardingStepAnswered = "OnboardingStepAnswered"
  case onboardingStepSkipped = "OnboardingStepSkipped"
  /// Under 13. The age answer is never sent.
  case ageGateStopped = "AgeGateStopped"

  case tipShown = "TipShown"
  case tipDismissed = "TipDismissed"
  /// The hint's thing was done, or its button tapped.
  case tipAction = "TipAction"

  /// A story clue was found; the detail is the beat id.
  case clueFound = "ClueFound"
  /// A story case was solved; the detail is the episode id.
  case caseSolved = "CaseSolved"

  /// Where the share sheet sent the invite link: `messages`, `copy` or `other`.
  case inviteShared = "InviteShared"
  /// `app` when an invite link opened the installed app, `after-install` when the first launch
  /// picked it up from the clipboard.
  case inviteLinkOpened = "InviteLinkOpened"

  /// The detail is the notification's kind.
  case pushReceived = "PushReceived"
  case pushOpened = "PushOpened"

  /// The detail is where the Plus paywall came up.
  case paywallShown = "PaywallShown"
  /// The detail is the product, made from its App Store id.
  case purchaseStarted = "PurchaseStarted"
  case purchaseCompleted = "PurchaseCompleted"
  /// The detail is a ``PurchaseFailure``, never the error's text.
  case purchaseFailed = "PurchaseFailed"
  /// The detail is where the paywall was; it closed with no purchase started.
  case paywallSkipped = "PaywallSkipped"
  case whatYouGetShown = "WhatYouGetShown"
  /// The detail is the quiz pack's slug.
  case quizStarted = "QuizStarted"
  case quizFinished = "QuizFinished"
  /// The detail is `side-by-side` or `reading`.
  case reportOpened = "ReportOpened"
  /// The weekly recap's card drew a week, once per week per phone; its sheet opened.
  case recapShown = "RecapShown"
  case recapOpened = "RecapOpened"
}

/// Why a purchase did not complete, as the only words that leave the phone.
public enum PurchaseFailure: String, CaseIterable, Hashable, Sendable {
  case cancelled
  /// Ask to Buy, or a bank's check.
  case pending
  /// StoreKit or the server could not verify the transaction.
  case unverified
  case failed
}

/// Where an invite link went out, as far as the share sheet tells.
public enum InviteChannel: String, CaseIterable, Hashable, Sendable {
  case messages
  case copy
  case other

  /// From the share sheet's `UIActivity.ActivityType` raw value.
  public init(activityType: String?) {
    self =
      switch activityType {
      case "com.apple.UIKit.activity.Message": .messages
      case "com.apple.UIKit.activity.CopyToPasteboard": .copy
      default: .other
      }
  }
}

/// How long the app stayed in front, as the only four answers that leave the phone.
public enum SessionLength: String, CaseIterable, Hashable, Sendable {
  case underOneMinute = "under-1m"
  case oneToThreeMinutes = "from-1m"
  case threeToTenMinutes = "from-3m"
  case tenMinutesOrMore = "from-10m"

  public init(_ time: Duration) {
    self =
      if time < .seconds(60) {
        .underOneMinute
      } else if time < .seconds(180) {
        .oneToThreeMinutes
      } else if time < .seconds(600) {
        .threeToTenMinutes
      } else {
        .tenMinutesOrMore
      }
  }
}

public struct ClientEventRule: Hashable, Sendable {
  public enum Detail: Hashable, Sendable {
    case none
    case id
    case oneOf([String])
  }

  public let detail: Detail
  public let required: Bool
  /// A whole number from 0 to ``ClientEvent/maxValue``.
  public let value: Bool

  public init(detail: Detail, required: Bool = false, value: Bool = false) {
    self.detail = detail
    self.required = required
    self.value = value
  }
}

extension ClientEventName {
  public var rule: ClientEventRule {
    switch self {
    case .appOpened, .openingWatched, .openingSkipped, .catPetted, .catCalled, .decoratingOpened,
      .shopOpened, .streakOpened, .profileOpened, .signInPromptShown, .ageGateStopped,
      .pickTonightOpened, .pickTonightMatched, .pickTonightPlanned, .mouseHidden, .mouseFound,
      .routineSent:
      ClientEventRule(detail: .none)
    case .catPlayed, .roomCustomised:
      ClientEventRule(detail: .id)
    case .widgetAdded, .widgetRemoved, .pushReceived, .pushOpened, .paywallShown,
      .purchaseStarted, .purchaseCompleted:
      ClientEventRule(detail: .id, required: true)
    case .trickDone, .trickTaught, .catChosen, .temperamentShown, .roomItemPlaced, .roomItemMoved,
      .roomItemPutAway, .shopItemViewed, .shopOfferViewed, .streakMilestoneSeen,
      .onboardingStepViewed, .onboardingStepAnswered, .onboardingStepSkipped, .tipShown,
      .tipDismissed, .tipAction, .clueFound, .caseSolved:
      ClientEventRule(detail: .id, required: true)
    case .shopItemBought, .shopBundleBought, .shopPurchaseUndone, .shopDailyGiftClaimed,
      .shopGiftSent:
      ClientEventRule(detail: .id, required: true, value: true)
    case .catFed:
      ClientEventRule(detail: .oneOf(["treat", "food"]), required: true)
    case .noteOpened:
      ClientEventRule(detail: .oneOf(["widget", "app"]), required: true)
    case .roomOpened:
      ClientEventRule(detail: .oneOf(["room", "city"]), required: true)
    case .widgetButtonTapped:
      ClientEventRule(detail: .oneOf(["pet", "treat"]), required: true)
    case .widgetKindAdded, .widgetKindRemoved:
      ClientEventRule(detail: .oneOf(WidgetKindDetail.allCases.map(\.rawValue)), required: true)
    case .sessionEnded:
      ClientEventRule(detail: .oneOf(SessionLength.allCases.map(\.rawValue)), required: true)
    case .signInPromptAnswered:
      ClientEventRule(detail: .oneOf(["accepted", "dismissed"]), required: true)
    case .inviteShared:
      ClientEventRule(detail: .oneOf(InviteChannel.allCases.map(\.rawValue)), required: true)
    case .inviteLinkOpened:
      ClientEventRule(detail: .oneOf(["app", "after-install"]), required: true)
    case .purchaseFailed:
      ClientEventRule(detail: .oneOf(PurchaseFailure.allCases.map(\.rawValue)), required: true)
    case .paywallSkipped, .quizStarted, .quizFinished: ClientEventRule(detail: .id, required: true)
    case .whatYouGetShown, .recapShown, .recapOpened: ClientEventRule(detail: .none)
    case .reportOpened:
      ClientEventRule(detail: .oneOf(["side-by-side", "reading"]), required: true)
    }
  }
}

/// An event's name as it goes on the wire, with its rule: one of the core's ``ClientEventName``s,
/// or one a feature module declares in its interface target (docs/modules.md), mirroring the
/// `events` of the module's `FeatureContract`.
public struct EventName: Hashable, Sendable {
  public let rawValue: String
  public let rule: ClientEventRule

  public init(_ rawValue: String, rule: ClientEventRule) {
    self.rawValue = rawValue
    self.rule = rule
  }

  /// A decoder's `userInfo` lists here, as `[EventName]`, the feature modules' events it accepts.
  /// Any other name outside ``ClientEventName`` is refused, as the server refuses it.
  public static let moduleEventsKey = CodingUserInfoKey(rawValue: "billet.moduleEvents")!
}

extension ClientEventName {
  public var eventName: EventName { EventName(rawValue, rule: rule) }
}

/// A decoded event that breaks its name's rule is refused.
public struct ClientEvent: Codable, Hashable, Sendable {
  /// Random per event, given when it is queued, so the server counts a retried batch once.
  /// Features record without one.
  public let id: UUID?
  public let name: EventName
  public let detail: String?
  public let value: Int?

  public static let maxValue = 100_000
  public static let maxDetailLength = 40

  public init(_ name: ClientEventName, detail: String? = nil, value: Int? = nil) {
    self.init(name.eventName, detail: detail, value: value)
  }

  public init(_ name: EventName, detail: String? = nil, value: Int? = nil, id: UUID? = nil) {
    self.id = id
    self.name = name
    self.detail = detail
    self.value = value
  }

  public func identified(_ id: UUID) -> ClientEvent {
    ClientEvent(name, detail: detail, value: value, id: id)
  }

  /// The core's name of this event; nil for a feature module's.
  public var coreName: ClientEventName? { ClientEventName(rawValue: name.rawValue) }

  public var problem: String? {
    let rule = name.rule
    if let detail {
      guard Self.isDetail(detail) else { return "\(name.rawValue) has a malformed detail" }
      switch rule.detail {
      case .none: return "\(name.rawValue) takes no detail"
      case .id: break
      case .oneOf(let words):
        guard words.contains(detail) else {
          return "\(name.rawValue) takes one of \(words.joined(separator: ", "))"
        }
      }
    } else if rule.required {
      return "\(name.rawValue) needs a detail"
    }
    if let value {
      guard rule.value else { return "\(name.rawValue) takes no value" }
      guard (0...Self.maxValue).contains(value) else {
        return "\(name.rawValue) has a value out of range"
      }
    }
    return nil
  }

  public static func isDetail(_ text: String) -> Bool {
    let scalars = Array(text.unicodeScalars)
    guard let first = scalars.first, scalars.count <= maxDetailLength, isLetter(first) else {
      return false
    }
    return scalars.dropFirst().allSatisfy { isLetter($0) || ("0"..."9").contains($0) || $0 == "-" }
  }

  /// Disallowed characters become hyphens, cut to ``maxDetailLength``: `Pet_Pose.v2` is
  /// `Pet-Pose-v2`. `nil` when it does not start with a letter.
  public static func detail(from raw: String) -> String? {
    let mapped = String(
      String.UnicodeScalarView(
        raw.unicodeScalars.prefix(maxDetailLength).map {
          isLetter($0) || ("0"..."9").contains($0) || $0 == "-" ? $0 : "-"
        }))
    return isDetail(mapped) ? mapped : nil
  }

  private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
    ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let raw = try container.decode(String.self, forKey: .name)
    let modules = decoder.userInfo[EventName.moduleEventsKey] as? [EventName] ?? []
    guard
      let known = ClientEventName(rawValue: raw)?.eventName
        ?? modules.first(where: { $0.rawValue == raw })
    else {
      throw DecodingError.dataCorruptedError(
        forKey: .name, in: container, debugDescription: "\(raw) is not a known event")
    }
    name = known
    id = try container.decodeIfPresent(UUID.self, forKey: .id)
    detail = try container.decodeIfPresent(String.self, forKey: .detail)
    value = try container.decodeIfPresent(Int.self, forKey: .value)
    if let problem {
      throw DecodingError.dataCorruptedError(
        forKey: .name, in: container, debugDescription: problem)
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encodeIfPresent(id, forKey: .id)
    try container.encode(name.rawValue, forKey: .name)
    try container.encodeIfPresent(detail, forKey: .detail)
    try container.encodeIfPresent(value, forKey: .value)
  }

  private enum CodingKeys: String, CodingKey {
    case id
    case name
    case detail
    case value
  }
}

/// A bare name, as older builds send it, or a ``ClientEvent``; equal when there is no detail.
/// Each keeps its form when encoded again.
public enum ReportedEvent: Codable, Hashable, Sendable {
  case name(ClientEventName)
  case event(ClientEvent)

  public var clientEvent: ClientEvent {
    switch self {
    case .name(let name): ClientEvent(name)
    case .event(let event): event
    }
  }

  public init(from decoder: any Decoder) throws {
    let single = try decoder.singleValueContainer()
    if let name = try? single.decode(ClientEventName.self) {
      self = .name(name)
    } else {
      self = .event(try single.decode(ClientEvent.self))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var single = encoder.singleValueContainer()
    switch self {
    case .name(let name): try single.encode(name)
    case .event(let event): try single.encode(event)
    }
  }
}

public struct ReportEventsRequest: Codable, Hashable, Sendable {
  public let events: [ReportedEvent]

  public static let maxEvents = 20

  public init(events: [ClientEvent]) {
    self.events = events.map(ReportedEvent.event)
  }

  public init(reported events: [ReportedEvent]) {
    self.events = events
  }

  public var clientEvents: [ClientEvent] { events.map(\.clientEvent) }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let events = try container.decode([ReportedEvent].self, forKey: .events)
    guard events.count <= Self.maxEvents else {
      throw DecodingError.dataCorruptedError(
        forKey: .events, in: container,
        debugDescription: "at most \(Self.maxEvents) events per request")
    }
    self.events = events
  }

  private enum CodingKeys: String, CodingKey {
    case events
  }
}
