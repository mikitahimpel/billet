import Foundation
import Wire

/// `AppFirstLaunched` (docs/analytics.md#the-first-launch): reported once per install, before any
/// account. A launch that is not the install's first never reports. The report waits
/// ``linkWait`` so a link that opened the first launch can name how it began; one that could not
/// be sent waits for the next launch.
@MainActor
public final class InstallReporter {
  /// What is kept on the phone between launches.
  public enum Record: Codable, Hashable, Sendable {
    case pending(installId: UUID, referrer: InstallReferrer, campaign: String?)
    /// Sent, refused as malformed, or not a first launch: nothing more to report.
    case done
  }

  /// A link that opens the first launch reaches the app right after it starts.
  public static let linkWait: Duration = .seconds(3)

  public private(set) var record: Record
  private let send: @Sendable (InstallReport) async throws(TransportError) -> Void
  private let storefront: @Sendable () async -> String?
  private let save: @MainActor (Record) -> Void
  private let wait: Duration
  /// Only this launch's links name how the install began, and only until the report leaves.
  private var namesReferrer: Bool

  /// `saved` is nil the first time this build runs; `firstLaunch` then says whether the install
  /// is new or an older build's, which never reports.
  public init(
    saved: Record?, firstLaunch: Bool, wait: Duration = linkWait,
    send: @escaping @Sendable (InstallReport) async throws(TransportError) -> Void,
    storefront: @escaping @Sendable () async -> String?,
    save: @escaping @MainActor (Record) -> Void
  ) {
    let decided = saved ?? Self.firstRecord(firstLaunch: firstLaunch)
    record = decided
    namesReferrer = saved == nil && firstLaunch
    self.wait = wait
    self.send = send
    self.storefront = storefront
    self.save = save
    if saved == nil { save(decided) }
  }

  /// A link the app was opened with; `invite` when it is an invite link.
  public func opened(_ url: URL, invite: Bool) {
    guard namesReferrer, case .pending(let installId, _, _) = record else { return }
    let referrer: InstallReferrer = invite ? .inviteLink : .link
    record = .pending(
      installId: installId, referrer: referrer, campaign: InstallReport.campaign(of: url))
    save(record)
  }

  /// Sends the report if one is waiting, after ``linkWait``.
  public func run() async {
    guard case .pending = record else { return }
    try? await Task.sleep(for: wait)
    namesReferrer = false
    guard case .pending(let installId, let referrer, let campaign) = record else { return }
    let report = InstallReport(
      installId: installId, referrer: referrer, campaign: campaign,
      storefront: await storefront())
    do throws(TransportError) {
      try await send(report)
    } catch {
      guard Self.isRefusal(error) else { return }
    }
    record = .done
    save(record)
  }

  private static func firstRecord(firstLaunch: Bool) -> Record {
    firstLaunch ? .pending(installId: UUID(), referrer: .direct, campaign: nil) : .done
  }

  private static func isRefusal(_ error: TransportError) -> Bool {
    switch error {
    case .api(.invalidRequest), .status(400): true
    case .network, .api, .status, .maintenance, .encoding, .decoding: false
    }
  }
}
