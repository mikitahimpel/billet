import Foundation
import Wire

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// The app's two web flow routes (`flowRoutes` in `@billet/contracts-flows/web-api`), signed in.
/// Both answer 404 until the `web-flows` and `web-claim` flags are on for everyone.
public struct WebClaimClient: Sendable {
  /// Whether the app may offer to take a claim code now.
  public var isOpen: @Sendable () async throws(TransportError) -> Bool
  public var claim: @Sendable (WebClaimRequest) async throws(TransportError) -> WebClaimResponse

  public init(
    isOpen: @escaping @Sendable () async throws(TransportError) -> Bool,
    claim: @escaping @Sendable (WebClaimRequest) async throws(TransportError) -> WebClaimResponse
  ) {
    self.isOpen = isOpen
    self.claim = claim
  }

  static let claimRoute = Route(.post, "/v1/flows/claim")
  static let openRoute = Route(.get, "/v1/flows/claim")

  /// A build with no server: never offered.
  public static let closed = WebClaimClient(
    isOpen: { () async throws(TransportError) in false },
    claim: { _ async throws(TransportError) in throw .api(.notFound) })

  public static func live(http: HTTPService, token: @escaping @Sendable () async -> String?)
    -> WebClaimClient
  {
    @Sendable func identity() async throws(TransportError) -> [String: String] {
      guard let token = await token() else { throw .api(.unauthorized) }
      return [Routes.authorizationHeader: Routes.bearerPrefix + token]
    }

    return WebClaimClient(
      isOpen: { () async throws(TransportError) in
        let request = HTTPRequest(
          method: openRoute.method, path: openRoute.path, headers: try await identity())
        do throws(TransportError) {
          try await http.performEmpty(request)
          return true
        } catch {
          if isNotFound(error) { return false }
          throw error
        }
      },
      claim: { (body) async throws(TransportError) in
        let request = try HTTPRequest.json(
          claimRoute.method, path: claimRoute.path, body: body, headers: try await identity())
        return try await http.perform(request, as: WebClaimResponse.self)
      })
  }

  /// The flow routes answer with their own error body, which may not read as an `ApiError`.
  public static func isNotFound(_ error: TransportError) -> Bool {
    if case .api(.notFound) = error { return true }
    if case .status(404) = error { return true }
    return false
  }
}
