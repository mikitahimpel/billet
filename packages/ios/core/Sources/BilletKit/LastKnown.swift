import Foundation

/// A card's words as a tab draws them: where things stand, and the step its capsule opens to.
public struct CardWords: Codable, Equatable, Sendable {
  public var status: String
  public var step: String
  public var yourTurn: Bool
  /// The step invites a partner instead of opening the card's sheet.
  public var invites: Bool

  public init(status: String, step: String, yourTurn: Bool = false, invites: Bool = false) {
    self.status = status
    self.step = step
    self.yourTurn = yourTurn
    self.invites = invites
  }
}

/// What a server-gated card showed when the server last answered.
public enum CardRecall: Codable, Equatable, Sendable {
  /// The server kept the card's feature closed to this phone.
  case hidden
  case shown(CardWords)
}

/// What a server-gated card draws on a frame. Every face but `hidden` has the card's full height,
/// so a tab never moves when the server's answer arrives (docs/design-system.md, rule 20).
public enum CardFace: Equatable, Sendable {
  case live(CardWords)
  /// Last launch's words, until the server answers again.
  case remembered(CardWords)
  /// Never answered on this phone yet: the card in its loading style.
  case placeholder
  case failed
  case hidden

  /// `live` is nil until the server has answered with something to show.
  public static func decide(
    live: CardWords?, closed: Bool, failed: Bool, recall: CardRecall?
  ) -> CardFace {
    if let live { return .live(live) }
    if closed { return .hidden }
    switch recall {
    case .shown(let words): return failed ? .failed : .remembered(words)
    case .hidden: return .hidden
    case nil: return failed ? .failed : .placeholder
    }
  }

  /// The words a card keeps for the next launch; nil keeps what it had.
  public var recall: CardRecall? {
    switch self {
    case .live(let words): .shown(words)
    case .hidden: .hidden
    case .remembered, .placeholder, .failed: nil
    }
  }
}

/// Where a card keeps its `CardRecall` across launches.
public typealias CardMemory = LastKnown<CardRecall>

/// The last value the server gave, kept across launches so a screen can draw from it on its first
/// frame instead of after a round trip. The app gives each value its own key in its own defaults;
/// tests and builds without a server use `none`.
public struct LastKnown<Value: Codable & Sendable>: Sendable {
  public let load: @Sendable () -> Value?
  public let save: @Sendable (Value) -> Void

  public init(
    load: @escaping @Sendable () -> Value?, save: @escaping @Sendable (Value) -> Void
  ) {
    self.load = load
    self.save = save
  }

  public static var none: LastKnown { LastKnown(load: { nil }, save: { _ in }) }

  /// `defaults` is thread-safe; it is only not marked `Sendable`.
  public static func stored(in defaults: UserDefaults, key: String) -> LastKnown {
    nonisolated(unsafe) let defaults = defaults
    return LastKnown(
      load: {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
      },
      save: { value in
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
      })
  }
}
