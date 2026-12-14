/// What a launch knows before anything is drawn, and whether it owes the person a What's new sheet.
///
/// The app writes no version until 1.1.0, so a phone with no last seen version is either a fresh
/// install or an update from 1.0.x. Onboarding tells them apart: 1.0 already saved that it was done,
/// and a fresh install hasn't been through it yet. A fresh install records its version without a
/// sheet, so it never sees one for the version it was installed with.
public struct WhatsNewLaunch: Equatable, Sendable {
  /// This build's version.
  public let current: AppVersion
  /// The version whose sheet was last closed, or that a fresh install started on.
  public let lastSeen: AppVersion?
  /// Onboarding was finished before this launch began.
  public let onboarded: Bool
  public let releases: [WhatsNewRelease]

  public init(
    current: AppVersion, lastSeen: AppVersion?, onboarded: Bool,
    releases: [WhatsNewRelease] = WhatsNewCatalog.releases
  ) {
    self.current = current
    self.lastSeen = lastSeen
    self.onboarded = onboarded
    self.releases = releases
  }

  public enum Decision: Equatable, Sendable {
    /// Show this release's sheet once Home is clear; the current version is remembered on close.
    case show(WhatsNewRelease)
    /// Nothing to show; remember the current version so the next update compares against it.
    case remember
    /// Nothing to show, and the current version is already remembered.
    case nothing
  }

  public var decision: Decision {
    guard let lastSeen else {
      guard onboarded else { return .remember }
      return newest(after: nil).map(Decision.show) ?? .remember
    }
    if let release = newest(after: lastSeen) { return .show(release) }
    return lastSeen == current ? .nothing : .remember
  }

  /// The newest release this build has reached that is newer than `seen`. An update that skips
  /// a release shows only the newest one.
  private func newest(after seen: AppVersion?) -> WhatsNewRelease? {
    releases.last { release in
      release.version <= current && seen.map { release.version > $0 } ?? true
    }
  }
}
