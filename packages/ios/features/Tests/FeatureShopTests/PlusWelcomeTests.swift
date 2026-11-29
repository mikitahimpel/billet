import Foundation
import Persistence
import Testing

@testable import FeatureShop

@Suite struct PlusWelcomeTests {
  nonisolated static let now = Date(timeIntervalSince1970: 1_790_000_000)

  private func invite(
    _ welcome: PlusWelcome, onboarded: Bool = true, paired: Bool = true, waiting: Bool = false,
    entry: PlusEntry = .offer, streaked: Bool = false, gifted: Bool = false
  ) -> PlusInvite? {
    welcome.invite(
      onboarded: onboarded, paired: paired, partnerWaiting: waiting, entry: entry,
      streaked: streaked, gifted: gifted)
  }

  @Test func aNewPairWithPlusOnOfferSeesTheWelcomeOnce() {
    #expect(invite(PlusWelcome()) == .welcome)
    #expect(invite(PlusWelcome(shownAt: Self.now)) == nil)
  }

  @Test func theFirstStreakAndTheFirstGiftEachBringTheCardOnceAfterTheWelcome() {
    var welcome = PlusWelcome()
    #expect(invite(welcome, streaked: true, gifted: true) == .welcome)
    welcome.markShown(.welcome, at: Self.now)
    #expect(invite(welcome) == nil)
    #expect(invite(welcome, streaked: true, gifted: true) == .firstGift)
    welcome.markShown(.firstGift, at: Self.now)
    #expect(invite(welcome, streaked: true, gifted: true) == .firstStreak)
    welcome.markShown(.firstStreak, at: Self.now)
    #expect(invite(welcome, streaked: true, gifted: true) == nil)
  }

  @Test(arguments: [
    (false, true, false, PlusEntry.offer), (true, false, false, .offer), (true, true, true, .offer),
    (true, true, false, .hidden), (true, true, false, .has), (true, true, false, .parcels(1)),
  ])
  func neverBeforeOnboardingWhileThePartnerWaitsOrWhenNotOnOffer(
    onboarded: Bool, paired: Bool, waiting: Bool, entry: PlusEntry
  ) {
    let welcomed = PlusWelcome(shownAt: Self.now)
    #expect(
      invite(PlusWelcome(), onboarded: onboarded, paired: paired, waiting: waiting, entry: entry)
        == nil)
    #expect(
      invite(
        welcomed, onboarded: onboarded, paired: paired, waiting: waiting, entry: entry,
        streaked: true, gifted: true) == nil)
  }

  @Test func whatWasShownStaysShownAndAnUnreadableFileCountsAsAllShown() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let storage = AppGroupStorage.directory(folder)
    let store = PlusWelcomeStore.storage(storage) { Self.now }
    #expect(store.load() == PlusWelcome())
    store.save(PlusWelcome(shownAt: Self.now))
    #expect(store.load().shownAt == Self.now)
    #expect(store.load().streakShownAt == nil)
    try Data("{".utf8).write(to: folder.appending(path: "plus-welcome.json"))
    #expect(store.load() == PlusWelcome.allShown(at: Self.now))
  }

  @Test func aFileFromBeforeTheNewMomentsStillReads() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    struct Before: Codable { var shownAt: Date }
    let storage = AppGroupStorage.directory(folder)
    try storage.writeJSON(Before(shownAt: Self.now), named: "plus-welcome.json")
    let store = PlusWelcomeStore.storage(storage) { Self.now }
    #expect(store.load() == PlusWelcome(shownAt: Self.now))
  }
}
