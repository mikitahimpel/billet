import Foundation

/// `POST /v1/flows/claim` (`ClaimRequest` in `@billet/contracts-flows/web-api`): the code the web
/// checkout's success page shows, ten symbols of the invite alphabet.
public struct WebClaimRequest: Codable, Hashable, Sendable {
  public let code: String

  public init(code: String) {
    self.code = code
  }
}

/// The Plus product the code bound to the account, and when its paid time ends (milliseconds).
public struct WebClaimResponse: Codable, Hashable, Sendable {
  public let productId: String
  public let expiresAt: Int

  public init(productId: String, expiresAt: Int) {
    self.productId = productId
    self.expiresAt = expiresAt
  }
}
