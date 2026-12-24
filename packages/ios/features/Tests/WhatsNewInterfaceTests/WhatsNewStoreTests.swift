import Synchronization
import Testing

@testable import WhatsNewInterface

private let item = WhatsNewItem(id: "a", symbol: "star", tint: .honey, title: "A", line: "A line.")
private let releases = [WhatsNewRelease(version: AppVersion(1, 1), items: [item])]

/// A memory over a variable, counting its writes.
private final class Remembered: Sendable {
  let version: Mutex<AppVersion?>
  let writes = Mutex(0)

  init(_ version: AppVersion?) { self.version = Mutex(version) }

  var memory: WhatsNewMemory {
    WhatsNewMemory(
      load: { self.version.withLock { $0 } },
      save: { saved in
        self.version.withLock { $0 = saved }
        self.writes.withLock { $0 += 1 }
      })
  }
}

@MainActor @Suite struct WhatsNewStoreTests {
  private func store(_ remembered: Remembered, onboarded: Bool) -> WhatsNewStore {
    .whatsNew(
      current: AppVersion(1, 1), onboarded: onboarded, memory: remembered.memory,
      releases: releases)
  }

  @Test func anUpdatedPhoneSeesItOnceAndNeverAgain() async {
    let remembered = Remembered(nil)
    let first = store(remembered, onboarded: true)
    #expect(first.state.isWaiting)
    first.send(.homeClear)
    #expect(first.state.shown == releases[0])
    first.send(.closed)
    await first.settled()
    #expect(remembered.version.withLock { $0 } == AppVersion(1, 1))

    let next = store(remembered, onboarded: true)
    #expect(next.state == .done)
    await next.settled()
    #expect(remembered.writes.withLock { $0 } == 1)
  }

  @Test func aFreshInstallNeverSeesIt() async {
    let remembered = Remembered(nil)
    let first = store(remembered, onboarded: false)
    #expect(first.state == .done)
    await first.settled()
    #expect(remembered.version.withLock { $0 } == AppVersion(1, 1))

    // Onboarding is done by the next launch; the version it started on is remembered.
    #expect(store(remembered, onboarded: true).state == .done)
  }

  @Test func aSheetLeftOpenComesBackNextLaunch() {
    let remembered = Remembered(nil)
    let first = store(remembered, onboarded: true)
    first.send(.homeClear)
    #expect(store(remembered, onboarded: true).state.isWaiting)
  }
}
