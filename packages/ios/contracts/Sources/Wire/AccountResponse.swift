/// `linked` is true once it can be recovered with Sign in with Apple. Only `GET /v1/account` fills the
/// rest, and only while unpaired: `partnerLeft` for an account deletion, `pairEnded` for any end this
/// account didn't make, `kept` when it keeps coins or pieces for its next pair.
public struct AccountResponse: Codable, Hashable, Sendable {
  public let userId: UserId
  public let linked: Bool
  public let partnerLeft: PartnerLeft?
  public let pairEnded: PairEnded?
  public let kept: KeptShare?

  public init(
    userId: UserId, linked: Bool, partnerLeft: PartnerLeft? = nil, pairEnded: PairEnded? = nil,
    kept: KeptShare? = nil
  ) {
    self.userId = userId
    self.linked = linked
    self.partnerLeft = partnerLeft
    self.pairEnded = pairEnded
    self.kept = kept
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    userId = try container.decode(UserId.self, forKey: .userId)
    linked = try container.decode(Bool.self, forKey: .linked)
    partnerLeft = try container.decodeIfPresent(PartnerLeft.self, forKey: .partnerLeft)
    // A reason newer than this build drops the notice, never the account.
    pairEnded = try? container.decodeIfPresent(PairEnded.self, forKey: .pairEnded)
    kept = try container.decodeIfPresent(KeptShare.self, forKey: .kept)
  }
}

/// `at` is epoch milliseconds.
public struct PartnerLeft: Codable, Hashable, Sendable {
  public enum Reason: String, Codable, Hashable, Sendable {
    case accountDeleted = "account-deleted"
  }

  public let reason: Reason
  public let at: Int

  public init(reason: Reason, at: Int) {
    self.reason = reason
    self.at = at
  }
}

/// How this account's last pair ended. A block reads as `partnerUnpaired`. `at` is epoch milliseconds.
public struct PairEnded: Codable, Hashable, Sendable {
  public enum Reason: String, Codable, Hashable, Sendable {
    case partnerUnpaired = "partner-unpaired"
    case partnerDeletedAccount = "partner-deleted-account"
  }

  public let reason: Reason
  public let at: Int

  public init(reason: Reason, at: Int) {
    self.reason = reason
    self.at = at
  }
}

/// What an unpaired account keeps for its next pair. `pieces` counts room pieces, inks and stamps.
public struct KeptShare: Codable, Hashable, Sendable {
  public let coins: Int
  public let pieces: Int

  public init(coins: Int, pieces: Int) {
    self.coins = coins
    self.pieces = pieces
  }
}
