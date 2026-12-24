/// One person this account blocked. `displayName` is the one they set, when they did; `at` is epoch milliseconds.
public struct BlockedPerson: Codable, Hashable, Sendable, Identifiable {
  public let userId: UserId
  public let displayName: String?
  public let at: Int

  public var id: String { userId.rawValue }

  public init(userId: UserId, displayName: String? = nil, at: Int) {
    self.userId = userId
    self.displayName = displayName
    self.at = at
  }
}

/// `GET /v1/blocks`, newest first.
public struct BlockedResponse: Codable, Hashable, Sendable {
  public let blocked: [BlockedPerson]

  public init(blocked: [BlockedPerson]) {
    self.blocked = blocked
  }
}
