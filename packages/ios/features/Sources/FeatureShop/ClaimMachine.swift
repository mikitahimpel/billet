import BilletKit
import Foundation
import Transport
import Wire

/// Why a claim code didn't add Plus.
public nonisolated enum ClaimFailure: Error, Equatable, Sendable {
  /// Unknown, expired, or no longer taken: the server says only "not found".
  case unknownCode
  /// Claimed already, by this account or another.
  case used
  /// The account said it is under 16.
  case notAllowed
  /// The network or the server; trying again is safe.
  case unavailable

  public init(_ error: TransportError) {
    if WebClaimClient.isNotFound(error) {
      self = .unknownCode
    } else if case .status(409) = error {
      self = .used
    } else if case .api(.subscriptionTaken) = error {
      self = .used
    } else if case .status(403) = error {
      self = .notAllowed
    } else {
      self = .unavailable
    }
  }
}

/// Finds the claim code in what was typed or pasted: the code itself in any case, grouped or not,
/// or the claim link the web checkout copies (`https://<api>/c/<code>`).
public nonisolated enum ClaimInput {
  static let linkPrefix = "/c/"

  public static func code(in text: String) -> String? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let code = bare(trimmed) { return code }
    // A word in a message can carry the sentence's comma or full stop.
    let words = trimmed.split(whereSeparator: \.isWhitespace).map {
      $0.trimmingCharacters(in: .punctuationCharacters)
    }
    return words.lazy.compactMap { linked($0) ?? bare($0) }.first
  }

  /// What the field keeps of a keystroke: the code's symbols, never longer than a code.
  public static func typed(_ text: String) -> String {
    String(InviteCode.cleaned(text).prefix(InviteCode.length))
  }

  private static func bare(_ text: String) -> String? {
    guard let code = InviteCode.parsed(text), code.rawValue.count == InviteCode.length else {
      return nil
    }
    return code.rawValue
  }

  private static func linked(_ text: String) -> String? {
    guard let url = URL(string: text), url.path().hasPrefix(linkPrefix) else { return nil }
    return bare(String(url.path().dropFirst(linkPrefix.count)))
  }
}

/// Taking a claim code from the web checkout. The server decides whether the app offers it at all
/// (the `web-claim` flag); until it says yes nothing of it shows.
public nonisolated enum ClaimMachine: Machine {
  public struct Entry: Equatable, Sendable {
    public var code: String
    /// What the last try ran into, shown under the field until the next keystroke.
    public var failure: ClaimFailure?

    public init(code: String = "", failure: ClaimFailure? = nil) {
      self.code = code
      self.failure = failure
    }

    public var isComplete: Bool { code.count == InviteCode.length }
  }

  public enum State: Equatable, Sendable {
    /// Not asked yet, or the last ask failed.
    case idle
    case checking
    /// Not offered: nothing of it shows.
    case closed
    case open(Entry)
    case claiming(Entry)
    case claimed(WebClaimResponse)

    public static let initial = State.idle

    public var isClaimed: Bool {
      switch self {
      case .claimed: true
      case .idle, .checking, .closed, .open, .claiming: false
      }
    }

    public var isOffered: Bool {
      switch self {
      case .open, .claiming, .claimed: true
      case .idle, .checking, .closed: false
      }
    }
  }

  public enum Event: Equatable, Sendable {
    /// The app came to the front signed in: ask the server whether claims are open.
    case appeared
    case checked(open: Bool)
    case checkFailed
    case typed(String)
    case claimTapped
    case claimed(WebClaimResponse)
    case refused(ClaimFailure)
  }

  public enum Output: Equatable, Sendable {
    case check
    case claim(String)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .idle, .closed:
      switch event {
      case .appeared: return (.checking, [.check])
      // Rejected: nothing is out and nothing is shown.
      case .checked, .checkFailed, .typed, .claimTapped, .claimed, .refused: return unchanged
      }

    case .checking:
      switch event {
      case .checked(let open): return (open ? .open(Entry()) : .closed, [])
      case .checkFailed: return (.idle, [])
      // Rejected: no field is shown while asking.
      case .appeared, .typed, .claimTapped, .claimed, .refused: return unchanged
      }

    case .open(var entry):
      switch event {
      case .typed(let text):
        entry.code = ClaimInput.typed(text)
        entry.failure = nil
        return (.open(entry), [])
      case .claimTapped:
        guard entry.isComplete else { return unchanged }
        entry.failure = nil
        return (.claiming(entry), [.claim(entry.code)])
      // Rejected: no request is out, and an open field stays open.
      case .appeared, .checked, .checkFailed, .claimed, .refused: return unchanged
      }

    case .claiming(var entry):
      switch event {
      case .claimed(let response): return (.claimed(response), [])
      case .refused(let failure):
        entry.failure = failure
        return (.open(entry), [])
      // Rejected: one claim at a time, and the field is locked while it is out.
      case .appeared, .checked, .checkFailed, .typed, .claimTapped: return unchanged
      }

    case .claimed:
      switch event {
      // Rejected: the code is spent; Plus shows in its own rows from here.
      case .appeared, .checked, .checkFailed, .typed, .claimTapped, .claimed, .refused:
        return unchanged
      }
    }
  }
}
