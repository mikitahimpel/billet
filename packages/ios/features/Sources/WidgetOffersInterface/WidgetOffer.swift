import Foundation

/// The offers to put a widget on screen. Each is shown at most once on a phone; its raw value is
/// the tip id `TipShown`, `TipAction` and `TipDismissed` carry (docs/widgets.md).
public enum WidgetOffer: String, CaseIterable, Codable, Hashable, Sendable {
  /// Right after the partner's drawing or note arrives: put it on the Lock Screen.
  case partnerNews = "widget-partner"
  /// An account that asked for widgets in onboarding and has none from its second day.
  case goal = "widget-goal"
}

/// What the partner sent last, as far as the offer needs it: what it is and when it came.
public struct PartnerArrival: Equatable, Hashable, Sendable {
  public enum Kind: Equatable, Hashable, Sendable {
    case drawing
    case note
  }

  public let kind: Kind
  public let at: Date

  public init(_ kind: Kind, at: Date) {
    self.kind = kind
    self.at = at
  }
}

/// An offer on Home, with what it shows.
public enum WidgetOfferShown: Equatable, Hashable, Sendable {
  /// The partner's drawing or note, previewed on a Lock Screen.
  case partnerNews(PartnerArrival.Kind)
  /// The cat's own offer, previewed on a Home Screen.
  case goal

  public var offer: WidgetOffer {
    switch self {
    case .partnerNews: .partnerNews
    case .goal: .goal
    }
  }
}
