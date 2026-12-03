import Foundation
import Synchronization
import Testing
import Wire

@testable import Transport

@MainActor
@Suite struct InstallReporterTests {
  final class Server: Sendable {
    let reports = Mutex<[InstallReport]>([])
    let answer: TransportError?

    init(_ answer: TransportError? = nil) {
      self.answer = answer
    }

    var send: @Sendable (InstallReport) async throws(TransportError) -> Void {
      { (report) async throws(TransportError) in
        self.reports.withLock { $0.append(report) }
        if let answer = self.answer { throw answer }
      }
    }
  }

  final class Saved {
    var records: [InstallReporter.Record] = []
  }

  private func reporter(
    _ server: Server, saved: InstallReporter.Record? = nil, firstLaunch: Bool = true,
    into kept: Saved = Saved()
  ) -> InstallReporter {
    InstallReporter(
      saved: saved, firstLaunch: firstLaunch, wait: .zero, send: server.send,
      storefront: { "FRA" }, save: { kept.records.append($0) })
  }

  @Test func aFirstLaunchReportsOnceAndIsDone() async {
    let server = Server()
    let kept = Saved()
    let reporter = reporter(server, into: kept)
    await reporter.run()
    await reporter.run()
    let reports = server.reports.withLock { $0 }
    #expect(reports.count == 1)
    #expect(reports.first?.referrer == .direct)
    #expect(reports.first?.storefront == "FRA")
    #expect(kept.records.last == .done)
  }

  @Test func aLaunchAfterAnOlderBuildNeverReports() async {
    let server = Server()
    let kept = Saved()
    let reporter = reporter(server, firstLaunch: false, into: kept)
    await reporter.run()
    #expect(server.reports.withLock { $0 }.isEmpty)
    #expect(kept.records == [.done])
  }

  @Test func anInviteLinkNamesTheReferrerAndCampaign() async throws {
    let server = Server()
    let reporter = reporter(server)
    reporter.opened(try #require(URL(string: "https://ourio.app/i/ABCD?ct=spring")), invite: true)
    await reporter.run()
    let report = try #require(server.reports.withLock { $0 }.first)
    #expect(report.referrer == .inviteLink)
    #expect(report.campaign == "spring")
  }

  @Test func aLinkOnALaterLaunchChangesNothing() async throws {
    let server = Server()
    let id = UUID()
    let reporter = reporter(
      server, saved: .pending(installId: id, referrer: .direct, campaign: nil))
    reporter.opened(try #require(URL(string: "ourio://room")), invite: false)
    await reporter.run()
    let report = try #require(server.reports.withLock { $0 }.first)
    #expect(report.referrer == .direct)
    #expect(report.installId == id.uuidString.lowercased())
  }

  @Test func aNetworkFailureWaitsForTheNextLaunch() async {
    let reporter = reporter(Server(.network("offline")))
    await reporter.run()
    guard case .pending = reporter.record else {
      Issue.record("expected the report to stay pending")
      return
    }
  }

  @Test func aRefusedReportIsNotSentAgain() async {
    let reporter = reporter(Server(.api(.invalidRequest)))
    await reporter.run()
    #expect(reporter.record == .done)
  }
}
