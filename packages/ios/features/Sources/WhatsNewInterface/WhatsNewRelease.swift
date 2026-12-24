/// One thing a release brings, as the What's new sheet lists it.
public struct WhatsNewItem: Identifiable, Hashable, Sendable {
  public let id: String
  /// An SF Symbol, drawn on a clay tile of `tint`.
  public let symbol: String
  public let tint: WhatsNewTint
  public let title: String
  /// One sentence; it may wrap.
  public let line: String

  public init(id: String, symbol: String, tint: WhatsNewTint, title: String, line: String) {
    self.id = id
    self.symbol = symbol
    self.tint = tint
    self.title = title
    self.line = line
  }
}

/// The clay tints an item's tile may take; the view maps them to the design package's colours.
public enum WhatsNewTint: String, CaseIterable, Sendable {
  case honey
  case blush
  case sage
  case lilac
}

/// What one App Store version brings.
public struct WhatsNewRelease: Hashable, Sendable {
  public let version: AppVersion
  public let items: [WhatsNewItem]

  public init(version: AppVersion, items: [WhatsNewItem]) {
    self.version = version
    self.items = items
  }

  public var title: String { "New in Ourio \(version.short)" }
}
