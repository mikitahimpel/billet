import BilletKit

/// What `PairingMachine` is doing, as far as sending an invite cares.
public enum InviteStatus: Equatable, Sendable {
  /// No invite is out. `failed` when the last try to make or check one did not work.
  case none(failed: Bool)
  /// A code is being made or claimed.
  case busy
  case out(code: String)
  case paired

  public init(_ state: PairingMachine.State, now: Int) {
    switch state {
    case .choosing(let failure, _): self = .none(failed: failure != nil)
    case .creating, .claiming: self = .busy
    case .waiting(let code, let expiresAt, _, _):
      self = expiresAt > now ? .out(code: code) : .none(failed: false)
    case .paired: self = .paired
    }
  }
}

/// One tap on Home's Invite: the share sheet with the link, after making a code when none is out.
/// A code that can't be made opens the pairing sheet, which says why and offers to try again.
public enum InviteSendMachine: Machine {
  public enum State: Equatable, Sendable {
    case idle
    case gettingCode
  }

  public enum Event: Equatable, Sendable {
    case tapped(InviteStatus)
    case pairingChanged(InviteStatus)
  }

  public enum Output: Equatable, Sendable {
    case createInvite
    case share(code: String)
    case openPairing
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.idle, .tapped(.out(let code))):
      return (.idle, [.share(code: code)])
    case (.idle, .tapped(.none)):
      return (.gettingCode, [.createInvite])
    case (.idle, .tapped(.busy)):
      return (.gettingCode, [])

    case (.gettingCode, .pairingChanged(.out(let code))):
      return (.idle, [.share(code: code)])
    case (.gettingCode, .pairingChanged(.none(failed: true))):
      return (.idle, [.openPairing])
    case (.gettingCode, .pairingChanged(.none(failed: false))),
      (.gettingCode, .pairingChanged(.paired)):
      return (.idle, [])

    case (.idle, .tapped(.paired)), (.idle, .pairingChanged),
      (.gettingCode, .tapped), (.gettingCode, .pairingChanged(.busy)):
      return (state, [])
    }
  }
}
