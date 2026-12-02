import Foundation

/// How a first launch began, as far as the app can tell.
public enum InstallReferrer: String, Codable, Hashable, Sendable, CaseIterable {
  case inviteLink = "invite-link"
  /// Another link to the app.
  case link
  case direct
}

/// `AppFirstLaunched`: an install's first launch, before any account, sent with no session. The id
/// is random, made for this report alone, so a retried report counts once; it is never sent with
/// anything else.
public struct InstallReport: Codable, Hashable, Sendable {
  public let installId: String
  public let referrer: InstallReferrer
  /// The `ct` or `utm_campaign` of the link that opened the first launch, as an event detail.
  public let campaign: String?
  /// The App Store storefront's country, ISO 3166-1 alpha-3 (`FRA`).
  public let storefront: String?

  /// A campaign or storefront that is not one is left out rather than sent.
  public init(installId: UUID, referrer: InstallReferrer, campaign: String?, storefront: String?) {
    self.installId = installId.uuidString.lowercased()
    self.referrer = referrer
    self.campaign = campaign.flatMap(ClientEvent.detail(from:))
    self.storefront = storefront.flatMap { Self.isStorefront($0) ? $0 : nil }
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    installId = try container.decode(String.self, forKey: .installId)
    referrer = try container.decode(InstallReferrer.self, forKey: .referrer)
    campaign = try container.decodeIfPresent(String.self, forKey: .campaign)
    storefront = try container.decodeIfPresent(String.self, forKey: .storefront)
    guard UUID(uuidString: installId) != nil, installId == installId.lowercased() else {
      throw DecodingError.dataCorruptedError(
        forKey: .installId, in: container, debugDescription: "not a lowercase UUID")
    }
    if let campaign, !ClientEvent.isDetail(campaign) {
      throw DecodingError.dataCorruptedError(
        forKey: .campaign, in: container, debugDescription: "not an event detail")
    }
    if let storefront, !Self.isStorefront(storefront) {
      throw DecodingError.dataCorruptedError(
        forKey: .storefront, in: container, debugDescription: "not a country code")
    }
  }

  /// The `ct`, else the `utm_campaign`, of a link's query.
  public static func campaign(of url: URL) -> String? {
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let value = { (name: String) in items.first { $0.name == name }?.value }
    return value("ct") ?? value("utm_campaign")
  }

  private static func isStorefront(_ code: String) -> Bool {
    code.count == 3 && code.unicodeScalars.allSatisfy { ("A"..."Z").contains($0) }
  }
}
