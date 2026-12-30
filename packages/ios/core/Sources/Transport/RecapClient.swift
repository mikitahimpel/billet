import Foundation
import Wire

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// The weekly recap on the Us tab (`recap.ts` in `@billet/contracts-http-api`), signed in. The
/// route answers 404 while the server keeps the recap closed to this phone (the `weekly-recap`
/// flag, open on dev); `week` reads that as nil, so no card shows.
public struct RecapClient: Sendable {
  public var week: @Sendable () async throws(TransportError) -> WeeklyRecapResponse?

  public init(week: @escaping @Sendable () async throws(TransportError) -> WeeklyRecapResponse?) {
    self.week = week
  }

  /// A build with no server: the recap never shows.
  public static let closed = RecapClient(week: { () async throws(TransportError) in nil })

  public static func live(http: HTTPService, token: @escaping @Sendable () async -> String?)
    -> RecapClient
  {
    RecapClient(week: { () async throws(TransportError) in
      guard let token = await token() else { throw .api(.unauthorized) }
      let request = HTTPRequest(
        method: Routes.getRecap.method, path: Routes.getRecap.path,
        headers: [Routes.authorizationHeader: Routes.bearerPrefix + token])
      do throws(TransportError) {
        return try await http.perform(request, as: WeeklyRecapResponse.self)
      } catch {
        if QuizClient.isNotFound(error) { return nil }
        throw error
      }
    })
  }
}
