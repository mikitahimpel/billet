import Foundation
import Testing

@testable import Wire

@Suite struct InstallReportWireTests {
  private func decode(_ json: String) throws -> InstallReport {
    try JSONDecoder().decode(InstallReport.self, from: Data(json.utf8))
  }

  @Test func theAppSendsALowercaseIdAndLeavesOutWhatIsNotACampaignOrCountry() throws {
    let id = try #require(UUID(uuidString: "0B7E2F4A-9C1D-4E8B-A3F6-5D2C8E1B7A90"))
    let report = InstallReport(
      installId: id, referrer: .link, campaign: "spring_letters 2026", storefront: "fr")
    #expect(report.installId == "0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90")
    #expect(report.campaign == "spring-letters-2026")
    #expect(report.storefront == nil)
  }

  @Test(arguments: [
    #"{"installId":"device-1","referrer":"direct"}"#,
    #"{"installId":"0B7E2F4A-9C1D-4E8B-A3F6-5D2C8E1B7A90","referrer":"direct"}"#,
    #"{"installId":"0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90","referrer":"facebook"}"#,
    #"{"installId":"0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90","referrer":"direct","storefront":"fr"}"#,
    #"{"installId":"0b7e2f4a-9c1d-4e8b-a3f6-5d2c8e1b7a90","referrer":"link","campaign":"a b"}"#,
  ])
  func aReportThatIsNotOneIsRejected(_ json: String) {
    #expect(throws: DecodingError.self) { try decode(json) }
  }

  @Test func theCampaignIsTheLinksCtElseItsUtmCampaign() throws {
    let both = try #require(URL(string: "https://ourio.app/i/K7QM4R2XHP?utm_campaign=b&ct=a"))
    let utm = try #require(URL(string: "https://ourio.app/?utm_campaign=b"))
    let none = try #require(URL(string: "ourio://invite/K7QM4R2XHP"))
    #expect(InstallReport.campaign(of: both) == "a")
    #expect(InstallReport.campaign(of: utm) == "b")
    #expect(InstallReport.campaign(of: none) == nil)
  }
}
