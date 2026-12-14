import Testing

@testable import WhatsNewInterface

@Suite struct WhatsNewCatalogTests {
  /// Enough to be worth a sheet, few enough to read before Continue.
  static let itemsPerRelease = 3...5

  @Test func everyReleaseHasThreeToFiveItemsWithUniqueIds() {
    for release in WhatsNewCatalog.releases {
      #expect(Self.itemsPerRelease.contains(release.items.count), "\(release.version)")
      #expect(Set(release.items.map(\.id)).count == release.items.count, "\(release.version)")
    }
  }

  @Test func releasesAreOldestFirstAndEachVersionOnce() {
    let versions = WhatsNewCatalog.releases.map(\.version)
    #expect(versions == versions.sorted())
    #expect(Set(versions).count == versions.count)
  }

  @Test func everyItemHasWords() {
    for item in WhatsNewCatalog.releases.flatMap(\.items) {
      #expect(!item.title.isEmpty && !item.line.isEmpty && !item.symbol.isEmpty, "\(item.id)")
    }
  }

  @Test func oneOneZeroListsWhatShipsInIt() {
    let ids = WhatsNewCatalog.latest(upTo: AppVersion(1, 1))?.items.map(\.id)
    #expect(
      ids == [
        "tier-lists", "couple-quiz", "calmer-games", "lock-screen-widgets", "clearer-pairing",
      ])
  }

  @Test func oneOneZeroHasItsEntry() {
    #expect(WhatsNewCatalog.latest(upTo: AppVersion(1, 1))?.version == AppVersion(1, 1))
    #expect(WhatsNewCatalog.latest(upTo: AppVersion(1, 1, 4))?.version == AppVersion(1, 1))
    #expect(WhatsNewCatalog.latest(upTo: AppVersion(1, 0, 9)) == nil)
  }
}

@Suite struct AppVersionTests {
  @Test(arguments: [
    ("1.1.0", AppVersion(1, 1, 0)), ("1.1", AppVersion(1, 1, 0)), ("2", AppVersion(2, 0, 0)),
    ("1.10.2", AppVersion(1, 10, 2)),
  ])
  func parses(_ text: String, _ version: AppVersion) {
    #expect(AppVersion(text) == version)
  }

  @Test(arguments: ["", "1.", "a.b", "1.2.3.4", "-1.0", "1..2"])
  func refuses(_ text: String) {
    #expect(AppVersion(text) == nil)
  }

  @Test func ordersByNumberNotText() {
    #expect(AppVersion(1, 9) < AppVersion(1, 10))
    #expect(AppVersion(1, 1, 0) == AppVersion(1, 1))
    #expect(AppVersion(1, 1).short == "1.1")
    #expect(AppVersion(1, 1, 2).short == "1.1.2")
  }
}
