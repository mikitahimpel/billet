import Foundation
import TiersInterface
import Transport
import Wire

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// Tier lists' routes, signed in. Every route answers 404 while the server keeps tier lists closed
/// to this phone (the `tier-lists` flag, open on dev); `home` reads that as nil, so nothing shows.
public struct TiersClient: Sendable {
  public var home: @Sendable () async throws(TransportError) -> TiersHome?
  public var game: @Sendable (String) async throws(TransportError) -> TierGame
  public var start: @Sendable (String) async throws(TransportError) -> TierGame
  public var save: @Sendable (SaveTierListRequest) async throws(TransportError) -> TierGame
  public var drop: @Sendable (String) async throws(TransportError) -> TiersHome

  public init(
    home: @escaping @Sendable () async throws(TransportError) -> TiersHome?,
    game: @escaping @Sendable (String) async throws(TransportError) -> TierGame,
    start: @escaping @Sendable (String) async throws(TransportError) -> TierGame,
    save: @escaping @Sendable (SaveTierListRequest) async throws(TransportError) -> TierGame,
    drop: @escaping @Sendable (String) async throws(TransportError) -> TiersHome
  ) {
    self.home = home
    self.game = game
    self.start = start
    self.save = save
    self.drop = drop
  }

  /// A build with no server: tier lists never show.
  public static let closed = TiersClient(
    home: { () async throws(TransportError) in nil },
    game: { _ async throws(TransportError) in throw .api(.notFound) },
    start: { _ async throws(TransportError) in throw .api(.notFound) },
    save: { _ async throws(TransportError) in throw .api(.notFound) },
    drop: { _ async throws(TransportError) in throw .api(.notFound) })

  public static func live(http: HTTPService, token: @escaping @Sendable () async -> String?)
    -> TiersClient
  {
    @Sendable func identity() async throws(TransportError) -> [String: String] {
      guard let token = await token() else { throw .api(.unauthorized) }
      return [Routes.authorizationHeader: Routes.bearerPrefix + token]
    }

    @Sendable func get<Response: Decodable & Sendable>(
      _ route: TiersRoute, as type: Response.Type
    ) async throws(TransportError) -> Response {
      let request = HTTPRequest(
        method: method(route), path: route.path, headers: try await identity())
      return try await http.perform(request, as: type)
    }

    @Sendable func post<Response: Decodable & Sendable>(
      _ route: TiersRoute, _ body: some Encodable & Sendable, as type: Response.Type
    ) async throws(TransportError) -> Response {
      let request = try HTTPRequest.json(
        method(route), path: route.path, body: body, headers: try await identity())
      return try await http.perform(request, as: type)
    }

    return TiersClient(
      home: { () async throws(TransportError) in
        do throws(TransportError) {
          return try await get(TiersRoutes.getTiers, as: TiersHome.self)
        } catch {
          if isNotFound(error) { return nil }
          throw error
        }
      },
      game: { (id) async throws(TransportError) in
        try await get(TiersRoutes.getTierGame(id), as: TierGame.self)
      },
      start: { (theme) async throws(TransportError) in
        try await post(
          TiersRoutes.startTierGame, StartTierGameRequest(theme: theme), as: TierGame.self)
      },
      save: { (body) async throws(TransportError) in
        try await post(TiersRoutes.saveTierList, body, as: TierGame.self)
      },
      drop: { (game) async throws(TransportError) in
        try await post(
          TiersRoutes.dropTierGame, TierGameRequest(game: game), as: TiersHome.self)
      })
  }

  private static func method(_ route: TiersRoute) -> HTTPMethod {
    switch route.method {
    case .get: .get
    case .post: .post
    }
  }

  public static func isNotFound(_ error: TransportError) -> Bool {
    if case .api(.notFound) = error { return true }
    if case .status(404) = error { return true }
    return false
  }
}
