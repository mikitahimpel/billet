/// Why a claim was refused. `unknown` is a wrong, used or replaced code; `blocked` reaches only
/// the partner who blocked.
public enum InviteRefusal: String, Codable, Hashable, Sendable {
  case unknown
  case expired
  case ownCode = "own-code"
  case blocked
}
