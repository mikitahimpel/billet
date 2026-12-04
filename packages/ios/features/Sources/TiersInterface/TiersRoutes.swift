/// A route of tier lists as plain data; the feature's client turns it into a request.
public struct TiersRoute: Equatable, Sendable {
  public enum Method: String, Sendable {
    case get = "GET"
    case post = "POST"
  }

  public let method: Method
  public let path: String

  public init(_ method: Method, _ path: String) {
    self.method = method
    self.path = path
  }
}

/// The routes of tier lists, mirroring `routes` in `packages/contracts/tiers/src/tiers-contract.ts`.
/// `TiersContractTests` reads that file, so a route changed there fails here until this follows.
public enum TiersRoutes {
  public static let getTiers = TiersRoute(.get, "/v1/tiers")
  public static let startTierGame = TiersRoute(.post, "/v1/tiers/games")
  public static let getTierGamePrefix = "/v1/tiers/games/"
  public static let saveTierList = TiersRoute(.post, "/v1/tiers/lists")
  public static let dropTierGame = TiersRoute(.post, "/v1/tiers/drop")

  public static func getTierGame(_ id: String) -> TiersRoute {
    TiersRoute(.get, getTierGamePrefix + id)
  }
}
