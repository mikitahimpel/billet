import Foundation
import Wire

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// The quiz in the Us tab (`quiz-api` in `@billet/contracts-flows`), signed in. Every route answers
/// 404 while the server keeps the quiz closed to this phone (the `pair-report` flag, open on dev);
/// `catalog` reads that as nil, so nothing of the quiz shows.
public struct QuizClient: Sendable {
  public var catalog: @Sendable () async throws(TransportError) -> QuizCatalogResponse?
  public var pack: @Sendable (String) async throws(TransportError) -> QuizPackResponse
  public var save:
    @Sendable (SaveQuizAnswersRequest) async throws(TransportError) -> QuizPackResponse
  /// "Answer again": clears both partners' answers.
  public var restart: @Sendable (String) async throws(TransportError) -> QuizPackResponse
  public var deleteMine: @Sendable (String) async throws(TransportError) -> QuizPackResponse

  public init(
    catalog: @escaping @Sendable () async throws(TransportError) -> QuizCatalogResponse?,
    pack: @escaping @Sendable (String) async throws(TransportError) -> QuizPackResponse,
    save:
      @escaping @Sendable (SaveQuizAnswersRequest) async throws(TransportError) ->
      QuizPackResponse,
    restart: @escaping @Sendable (String) async throws(TransportError) -> QuizPackResponse,
    deleteMine: @escaping @Sendable (String) async throws(TransportError) -> QuizPackResponse
  ) {
    self.catalog = catalog
    self.pack = pack
    self.save = save
    self.restart = restart
    self.deleteMine = deleteMine
  }

  /// A build with no server: the quiz never shows.
  public static let closed = QuizClient(
    catalog: { () async throws(TransportError) in nil },
    pack: { _ async throws(TransportError) in throw .api(.notFound) },
    save: { _ async throws(TransportError) in throw .api(.notFound) },
    restart: { _ async throws(TransportError) in throw .api(.notFound) },
    deleteMine: { _ async throws(TransportError) in throw .api(.notFound) })

  public static func live(http: HTTPService, token: @escaping @Sendable () async -> String?)
    -> QuizClient
  {
    @Sendable func identity() async throws(TransportError) -> [String: String] {
      guard let token = await token() else { throw .api(.unauthorized) }
      return [Routes.authorizationHeader: Routes.bearerPrefix + token]
    }

    @Sendable func post(_ route: Route, _ body: some Encodable & Sendable)
      async throws(TransportError) -> QuizPackResponse
    {
      let request = try HTTPRequest.json(
        route.method, path: route.path, body: body, headers: try await identity())
      return try await http.perform(request, as: QuizPackResponse.self)
    }

    return QuizClient(
      catalog: { () async throws(TransportError) in
        let request = HTTPRequest(
          method: Routes.getQuiz.method, path: Routes.getQuiz.path, headers: try await identity())
        do throws(TransportError) {
          return try await http.perform(request, as: QuizCatalogResponse.self)
        } catch {
          if isNotFound(error) { return nil }
          throw error
        }
      },
      pack: { (slug) async throws(TransportError) in
        let route = Routes.getQuizPack(slug: slug)
        let request = HTTPRequest(
          method: route.method, path: route.path, headers: try await identity())
        return try await http.perform(request, as: QuizPackResponse.self)
      },
      save: { (body) async throws(TransportError) in
        try await post(Routes.saveQuizAnswers, body)
      },
      restart: { (slug) async throws(TransportError) in
        try await post(Routes.restartQuiz, QuizPackRequest(pack: slug))
      },
      deleteMine: { (slug) async throws(TransportError) in
        try await post(Routes.deleteQuizAnswers, QuizPackRequest(pack: slug))
      })
  }

  public static func isNotFound(_ error: TransportError) -> Bool {
    if case .api(.notFound) = error { return true }
    if case .status(404) = error { return true }
    return false
  }
}
