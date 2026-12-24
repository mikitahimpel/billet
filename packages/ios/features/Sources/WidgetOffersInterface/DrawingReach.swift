import ProfileInterface

/// Where a drawing sent now shows up for the partner, as the canvas says it: on their Lock Screen
/// when their phone has the Drawing widget, otherwise in the app. Only the yes or no the partner's
/// phone reports through `PairResponse.partnerHasDrawingWidget`.
public enum DrawingReach: Equatable, Sendable {
  /// Their phone has the Drawing widget.
  case lockScreen
  /// It doesn't: they see it in the app.
  case app
  /// The server hasn't said (an older server, or no answer yet).
  case unknown

  public init(partnerHasDrawingWidget: Bool?) {
    switch partnerHasDrawingWidget {
    case true?: self = .lockScreen
    case false?: self = .app
    case nil: self = .unknown
    }
  }

  public func line(partner: PartnerWords) -> String {
    switch self {
    case .lockScreen: "Lands on \(partner.possessive) Lock Screen"
    case .app: "\(partner.sentenceStart) sees it in the app: no Lock Screen widget yet"
    case .unknown: "Shows on \(partner.possessive) Lock Screen if they have the widget"
    }
  }

  public var symbol: String {
    switch self {
    case .lockScreen: "lock.fill"
    case .app, .unknown: "iphone"
    }
  }

  /// The + menu's entry for the canvas, once there is a partner.
  public static func menuTitle(partner: PartnerWords) -> String {
    "Draw on \(partner.possessive) Lock Screen"
  }
}
