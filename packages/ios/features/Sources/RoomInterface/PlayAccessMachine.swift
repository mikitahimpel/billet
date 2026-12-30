import BilletKit
import KitchenInterface
import Wire

/// What the server says of the chest's Plus games for this pair (docs/games-in-room.md#access).
/// Until it has answered, and while the place is off for the pair, nothing is locked: the server
/// still refuses a start it does not allow, so the phone never unlocks anything by guessing.
public enum PlayAccessMachine: Machine {
  public enum State: Equatable, Sendable {
    /// Never asked, or the last ask failed with nothing known before.
    case unknown
    /// Asking; `known` is the last answer, shown meanwhile.
    case asking(known: PlayResponse?)
    case known(PlayResponse)
    /// The server has no place for this pair or build: every game is open.
    case off

    /// What the rows show now.
    public var shown: PlayResponse? {
      switch self {
      case .unknown, .off: nil
      case .asking(let known): known
      case .known(let response): response
      }
    }

    public func access(of game: PlayGame) -> PlayAccess {
      shown?.access(of: game) ?? .free
    }

    /// A recipe the server did not list, or a server before the kitchen's Plus items, is free.
    public func access(of recipe: Recipe) -> KitchenAccess {
      shown?.kitchen?.access(ofRecipe: recipe.rawValue) ?? .free
    }

    /// One the server did not list, or a server before the kitchen's Plus items, is for sale.
    public func access(of appliance: Appliance) -> ApplianceAccess {
      shown?.kitchen?.access(ofAppliance: appliance.rawValue) ?? .buyable
    }

    /// The kitchen's locked recipes and the appliances Plus brings, for the book and the Shop.
    public var kitchenGate: KitchenGate {
      KitchenGate(
        lockedRecipes: Set(Recipe.allCases.filter { access(of: $0) == .locked }),
        plusAppliances: Set(Appliance.allCases.filter { access(of: $0) == .plus }))
    }
  }

  public enum Event: Equatable, Sendable {
    /// The sheet opened, Home came back, or a purchase finished.
    case ask
    case answered(PlayResponse)
    /// `GET /v1/play` answered 404.
    case off
    case failed
  }

  public enum Output: Equatable, Sendable {
    case fetch
  }

  public static let initial = State.unknown

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.unknown, .ask), (.off, .ask):
      return (.asking(known: nil), [.fetch])
    case (.known(let response), .ask):
      return (.asking(known: response), [.fetch])
    case (.asking, .ask):
      return (state, [])

    case (.asking, .answered(let response)):
      return (.known(response), [])
    case (.asking, .off):
      return (.off, [])
    case (.asking(let known), .failed):
      return (known.map(State.known) ?? .unknown, [])

    case (.unknown, .answered), (.unknown, .off), (.unknown, .failed),
      (.known, .answered), (.known, .off), (.known, .failed),
      (.off, .answered), (.off, .off), (.off, .failed):
      return (state, [])
    }
  }
}

/// How a game's row on the sheet reads, from its access.
public enum PlayRowMark: Equatable, Sendable {
  /// As any game: its line and a chevron.
  case plain
  /// "Your first game is free" under the line.
  case firstFree
  /// A "Plus" chip where the chevron was.
  case plus

  public init(_ access: PlayAccess) {
    switch access {
    case .free, .plus: self = .plain
    case .freeGameLeft: self = .firstFree
    case .locked: self = .plus
    }
  }
}

/// What a tap on a game does: open it, or open its locked page. A game going on always opens; a
/// locked one stops only a new game.
public enum PlayTap: Equatable, Sendable {
  case open
  case locked

  public init(_ access: PlayAccess, going: Bool) {
    switch access {
    case .free, .freeGameLeft, .plus: self = .open
    case .locked: self = going ? .open : .locked
    }
  }

  /// A new game inside an open one ("Another board", the next case, a new hide).
  public static func newGame(_ access: PlayAccess) -> PlayTap {
    PlayTap(access, going: false)
  }
}
