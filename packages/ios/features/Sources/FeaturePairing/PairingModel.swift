import BilletKit
import Foundation
import Observation
import Transport

/// Runs ``PairingMachine`` against the backend.
@MainActor
@Observable
public final class PairingModel {
  private let store: Store<PairingMachine>

  public var state: PairingMachine.State { store.state }

  /// Starts on the invite `invites` kept while it has not run out, so a relaunch shows the same code.
  public init(api: APIClient, invites: InviteKeeper = .none, now: Date = .now) {
    let kept = invites.load().flatMap {
      $0.expiresAt > Int(now.timeIntervalSince1970 * 1000) ? $0 : nil
    }
    let initial =
      kept.map {
        PairingMachine.State.waiting(code: $0.code, expiresAt: $0.expiresAt, request: 0, misses: 0)
      }
      ?? .initial
    store = Store<PairingMachine>(initial: initial) { output in
      await PairingMachine.run(output, api: api, invites: invites)
    }
  }

  public func createInvite() { store.send(.createRequested) }
  public func submit(code: String) { store.send(.codeSubmitted(code)) }
  public func cancel() { store.send(.cancelled) }
  /// Asks whether the partner has claimed the shown invite.
  public func tick() { store.send(.ticked) }
  /// When the shown invite is checked next; nil while none is out or it has run out.
  public func nextCheck(now: Date = .now) -> Duration? {
    PairingMachine.nextCheck(state, now: Int(now.timeIntervalSince1970 * 1000))
  }
  /// While an invite is shown.
  public var isWaiting: Bool {
    if case .waiting = state { true } else { false }
  }
  public func settled() async { await store.settled() }
}

extension PairingFailure {
  /// What the screen tells the user.
  public var message: String {
    switch self {
    case .invalidCode:
      String(
        localized: "That code doesn't match an invite. Check it, or ask your partner for a new one."
      )
    case .expiredCode:
      String(
        localized: "That code has expired. Codes last 24 hours: ask your partner for a new one.")
    case .ownCode:
      String(localized: "That's your own code. Send it to your partner so they can enter it.")
    case .blockedPartner:
      String(localized: "You blocked the person who sent this code, so you can't pair with them.")
    case .alreadyPaired:
      String(localized: "You already have a partner. Unpair in Settings before pairing again.")
    case .signedOut:
      String(localized: "This phone was signed out. Open Ourio again to sign back in.")
    case .unavailable:
      String(localized: "Ourio can't reach its server right now. Try again in a moment.")
    }
  }
}
