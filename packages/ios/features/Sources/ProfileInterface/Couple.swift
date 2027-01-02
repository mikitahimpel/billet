import Foundation

/// The pair on the server: which account holds each monogram.
public struct PairMembers: Codable, Hashable, Sendable {
  public var pairID: String
  /// User ids by monogram.
  public var users: [String: String]

  public init(pairID: String, users: [String: String]) {
    self.pairID = pairID
    self.users = users
  }
}

/// The two partners on this device and the day they got together. Monograms and names are for
/// display; once paired, `pair` ties each monogram to an account.
public struct Couple: Codable, Hashable, Sendable {
  /// Monograms, first partner first.
  public var partners: [String]
  public var togetherSince: Date
  /// Which partner is holding the phone: the signed-in account once paired, switched on the Us tab
  /// before that.
  public var viewer: String
  /// By monogram; the monograms stay their ids everywhere else.
  public var names: [String: String]? = nil
  /// Nil until this phone is paired on a server.
  public var pair: PairMembers? = nil
  /// True once the holder chose `togetherSince` and no pair has taken a day of its own yet.
  public var togetherSinceChosen: Bool? = nil

  public init(
    partners: [String], togetherSince: Date, viewer: String, names: [String: String]? = nil,
    pair: PairMembers? = nil
  ) {
    self.partners = partners
    self.togetherSince = togetherSince
    self.viewer = viewer
    self.names = names
    self.pair = pair
  }

  public var other: String { viewer == partners[0] ? partners[1] : partners[0] }

  /// The name the holder gave, or a label while this phone lacks it: "You" for the holder, "Partner"
  /// for the other one. Never the monogram, which is an id and reads like someone else's initial.
  public func name(of partner: String) -> String {
    if let name = chosenName(of: partner) { return name }
    return partner == viewer ? "You" : "Partner"
  }

  /// The name the holder gave, or nil while this phone lacks it: for copy, which then says "your
  /// partner" through `words(for:)` instead of a label.
  public func knownName(of partner: String) -> String? {
    chosenName(of: partner)
  }

  /// How a sentence names `partner`: by name when this phone has it, "your partner" otherwise.
  public func words(for partner: String) -> PartnerWords {
    PartnerWords(name: knownName(of: partner))
  }

  /// Either partner mid-sentence: a name, or "you" for the holder and "your partner" for the other.
  public func subject(_ partner: String) -> String {
    guard partner == viewer else { return words(for: partner).subject }
    return knownName(of: partner) ?? "you"
  }

  /// Either partner at the start of a sentence or as a byline: a name, or "You" for the holder and
  /// "Your partner" for the other.
  public func sentenceStart(_ partner: String) -> String {
    guard partner == viewer else { return words(for: partner).sentenceStart }
    return knownName(of: partner) ?? "You"
  }

  /// The partner whose name this phone doesn't have: drawn without an initial.
  public func isUnknownPartner(_ partner: String) -> Bool {
    partner != viewer && chosenName(of: partner) == nil
  }

  /// "How are you, Anya?", or without the name while the holder skipped it.
  public var greeting: String { Self.greeting(knownName(of: viewer)) }

  public static func greeting(_ holder: String?) -> String {
    holder.map { "How are you, \($0)?" } ?? "How are you?"
  }

  private func chosenName(of partner: String) -> String? {
    names?[partner].flatMap { $0.isEmpty ? nil : $0 }
  }

  /// `togetherSince` once paired: with no partner on the server there are no days together to count.
  public var pairedSince: Date? { pair == nil ? nil : togetherSince }

  /// Day one counts as day 1; nil until paired.
  public func daysTogether(on day: Date = .now) -> Int? {
    guard pair != nil else { return nil }
    return Self.days(since: togetherSince, on: day)
  }

  /// Day one counts as day 1.
  public static func days(since start: Date, on day: Date = .now) -> Int {
    let cal = Calendar.current
    let days =
      cal.dateComponents(
        [.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: day)
      )
      .day ?? 0
    return days + 1
  }

  /// What stands in for the days together before pairing.
  public static let waitingLine = "Waiting for your partner"

  /// "Day 12 together", or the wait for the partner while unpaired.
  public static func dayLine(_ days: Int?) -> String {
    days.map { "Day \($0) together" } ?? waitingLine
  }

  /// First launch is day 1 until the couple sets their date.
  public static func starter(now: Date = .now) -> Couple {
    Couple(partners: ["L", "M"], togetherSince: Calendar.current.startOfDay(for: now), viewer: "L")
  }
}

extension Notification.Name {
  /// The couple was saved by another `CoupleStore`, so the one on screen reads it again.
  public static let coupleChanged = Notification.Name("com.ourio.app.couple-changed")
}
