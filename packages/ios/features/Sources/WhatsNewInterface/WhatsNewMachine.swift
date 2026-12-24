import BilletKit

/// The What's new sheet after an update: decided at launch, shown once Home is on screen with
/// nothing over it, and never again once it is closed.
public enum WhatsNewMachine: Machine {
  /// A sheet owed for `release`, closed by remembering `current`.
  public struct Due: Equatable, Sendable {
    public let release: WhatsNewRelease
    public let current: AppVersion

    public init(release: WhatsNewRelease, current: AppVersion) {
      self.release = release
      self.current = current
    }
  }

  public enum State: Equatable, Sendable {
    /// The launch hasn't been read yet.
    case deciding
    /// Owed, waiting for Home to be on screen with no onboarding, splash or sheet over it.
    case waiting(Due)
    case showing(Due)
    /// Nothing more this launch.
    case done

    public static let initial = State.deciding
  }

  public enum Event: Equatable, Sendable {
    case launched(WhatsNewLaunch)
    /// Home is on screen, in front, with nothing over it.
    case homeClear
    /// Continue, the close button or a swipe down.
    case closed
  }

  public enum Output: Equatable, Sendable {
    case remember(AppVersion)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .deciding:
      switch event {
      case .launched(let launch): return decided(launch)
      // Rejected: nothing is owed before the launch is read.
      case .homeClear, .closed: return unchanged
      }

    case .waiting(let due):
      switch event {
      case .homeClear: return (.showing(due), [])
      // Rejected: a launch is read once; nothing is on screen to close.
      case .launched, .closed: return unchanged
      }

    case .showing(let due):
      switch event {
      case .closed: return (.done, [.remember(due.current)])
      // Rejected: a launch is read once; the sheet is already up.
      case .launched, .homeClear: return unchanged
      }

    case .done:
      switch event {
      // Rejected: once closed or not owed, nothing brings it back this launch.
      case .launched, .homeClear, .closed: return unchanged
      }
    }
  }

  private static func decided(_ launch: WhatsNewLaunch) -> (State, [Output]) {
    switch launch.decision {
    case .show(let release):
      return (.waiting(Due(release: release, current: launch.current)), [])
    case .remember:
      return (.done, [.remember(launch.current)])
    case .nothing:
      return (.done, [])
    }
  }
}

extension WhatsNewMachine.State {
  /// The release on screen, for the sheet's `isPresented`.
  public var shown: WhatsNewRelease? {
    switch self {
    case .showing(let due): due.release
    case .deciding, .waiting, .done: nil
    }
  }

  public var isWaiting: Bool {
    switch self {
    case .waiting: true
    case .deciding, .showing, .done: false
    }
  }
}
