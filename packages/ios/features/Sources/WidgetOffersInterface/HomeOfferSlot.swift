/// Home shows at most one offer per open of the app. The first offer to claim the slot in an open
/// has it; any other waits for a later open. The slot is freed when the app goes to the background.
public struct HomeOfferSlot: Equatable, Sendable {
  /// The offers that share Home.
  public enum Offer: Equatable, Sendable {
    /// The notification primer after the partner did something for you.
    case notifications
    /// A widget offer (`WidgetOfferMachine`).
    case widget
  }

  public private(set) var holder: Offer?

  public init() {}

  /// Whether `offer` has the slot now: it is free, or `offer` already holds it.
  public mutating func claim(_ offer: Offer) -> Bool {
    guard let holder else {
      self.holder = offer
      return true
    }
    return holder == offer
  }

  /// Another offer has this open.
  public func isHeld(byOtherThan offer: Offer) -> Bool {
    holder.map { $0 != offer } ?? false
  }

  public mutating func free() {
    holder = nil
  }
}
