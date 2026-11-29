import Foundation
import Persistence

/// When the one card about Plus may show on Home. Three moments may bring it, each once: after
/// onboarding, after the pair's first streak and after their first gift to each other. It shows to
/// a pair that is together, has nothing from the partner waiting and has Plus on offer. Once a
/// moment's card has been on screen it never comes back, dismissed or not.
public enum PlusInvite: String, Equatable, Sendable, CaseIterable {
  case welcome
  case firstStreak
  case firstGift

  public var title: String {
    switch self {
    case .welcome: "Ourio Plus"
    case .firstStreak: "Your first streak"
    case .firstGift: "Your first gift"
    }
  }

  public var text: String {
    switch self {
    case .welcome:
      "If you'd like, a parcel every month for the two of you. Everything else stays free."
    case .firstStreak:
      "Well kept. If you'd like more for the room, Plus brings a parcel every month. "
        + "Everything else stays free."
    case .firstGift:
      "Lovely. If you'd like, Plus brings a parcel every month to choose something together. "
        + "Everything else stays free."
    }
  }
}

public nonisolated struct PlusWelcome: Codable, Equatable, Sendable {
  /// The welcome's card. The name stays: phones keep it in the file.
  public var shownAt: Date?
  public var streakShownAt: Date?
  public var giftShownAt: Date?

  public init(shownAt: Date? = nil, streakShownAt: Date? = nil, giftShownAt: Date? = nil) {
    self.shownAt = shownAt
    self.streakShownAt = streakShownAt
    self.giftShownAt = giftShownAt
  }

  /// Every moment as shown, for a file that can't be read.
  public static func allShown(at date: Date) -> PlusWelcome {
    PlusWelcome(shownAt: date, streakShownAt: date, giftShownAt: date)
  }

  public func shown(_ invite: PlusInvite) -> Bool {
    switch invite {
    case .welcome: shownAt != nil
    case .firstStreak: streakShownAt != nil
    case .firstGift: giftShownAt != nil
    }
  }

  public mutating func markShown(_ invite: PlusInvite, at date: Date) {
    switch invite {
    case .welcome: shownAt = date
    case .firstStreak: streakShownAt = date
    case .firstGift: giftShownAt = date
    }
  }

  /// The card due now, if any: the welcome first, then a gift, then a streak.
  public func invite(
    onboarded: Bool, paired: Bool, partnerWaiting: Bool, entry: PlusEntry, streaked: Bool,
    gifted: Bool
  ) -> PlusInvite? {
    guard onboarded, paired, !partnerWaiting else { return nil }
    switch entry {
    case .offer: break
    case .hidden, .parcels, .has: return nil
    }
    if !shown(.welcome) { return .welcome }
    if gifted, !shown(.firstGift) { return .firstGift }
    if streaked, !shown(.firstStreak) { return .firstStreak }
    return nil
  }
}

/// Keeps ``PlusWelcome`` in the App Group. A file that can't be read counts as shown: at worst
/// the card is never offered.
public nonisolated struct PlusWelcomeStore: Sendable {
  public var load: @Sendable () -> PlusWelcome
  public var save: @Sendable (PlusWelcome) -> Void

  public init(
    load: @escaping @Sendable () -> PlusWelcome, save: @escaping @Sendable (PlusWelcome) -> Void
  ) {
    self.load = load
    self.save = save
  }

  public static func storage(_ storage: AppGroupStorage, now: @escaping @Sendable () -> Date)
    -> PlusWelcomeStore
  {
    let name = "plus-welcome.json"
    return PlusWelcomeStore(
      load: {
        do throws(PersistenceError) {
          return try storage.readJSON(PlusWelcome.self, named: name) ?? PlusWelcome()
        } catch {
          return PlusWelcome.allShown(at: now())
        }
      },
      save: { welcome in try? storage.writeJSON(welcome, named: name) })
  }
}
