/// A widget kind as `WidgetKindAdded` names it: the kind without `com.ourio.app.`, dots as hyphens.
/// The same closed list as `widgetKindDetails` in `packages/contracts/domain/src/metrics.ts`.
public enum WidgetKindDetail: String, CaseIterable, Codable, Hashable, Sendable {
  case cat
  case us
  case partner
  case coins
  case memory
  case day
  case block
  case lockUs = "lock-us"
  case lockStreak = "lock-streak"
  case lockCat = "lock-cat"
  case lockPartner = "lock-partner"
  case note
  case drawing
  /// A kind this build doesn't name, so a new widget is counted before the list grows.
  case other

  static let prefix = "com.ourio.app."

  /// `com.ourio.app.lock.us` is `lockUs`; anything outside the list is `other`.
  public init(kind: String) {
    guard kind.hasPrefix(Self.prefix) else {
      self = .other
      return
    }
    let name = kind.dropFirst(Self.prefix.count).replacingOccurrences(of: ".", with: "-")
    self = WidgetKindDetail(rawValue: name) ?? .other
  }

  /// Shows the partner's drawings or notes, so a new one from them reaches this screen.
  public var showsPartnerNews: Bool {
    switch self {
    case .partner, .lockPartner, .note, .drawing: true
    case .cat, .us, .coins, .memory, .day, .block, .lockUs, .lockStreak, .lockCat, .other: false
    }
  }
}
