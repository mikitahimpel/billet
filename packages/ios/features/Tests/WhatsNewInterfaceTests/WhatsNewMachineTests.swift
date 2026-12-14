import Testing

@testable import WhatsNewInterface

private let item = WhatsNewItem(id: "a", symbol: "star", tint: .honey, title: "A", line: "A line.")
private let oneOne = WhatsNewRelease(version: AppVersion(1, 1), items: [item])
private let oneTwo = WhatsNewRelease(version: AppVersion(1, 2), items: [item])
private let releases = [oneOne, oneTwo]

private func launch(
  _ current: AppVersion, lastSeen: AppVersion?, onboarded: Bool
) -> WhatsNewLaunch {
  WhatsNewLaunch(current: current, lastSeen: lastSeen, onboarded: onboarded, releases: releases)
}

private let due = WhatsNewMachine.Due(release: oneOne, current: AppVersion(1, 1))
private let updated = launch(AppVersion(1, 1), lastSeen: nil, onboarded: true)

private let allStates: [WhatsNewMachine.State] = [.deciding, .waiting(due), .showing(due), .done]
private let allEvents: [WhatsNewMachine.Event] = [.launched(updated), .homeClear, .closed]

@Suite struct WhatsNewDecisionTests {
  @Test func aFreshInstallRemembersItsVersionAndShowsNothing() {
    #expect(launch(AppVersion(1, 1), lastSeen: nil, onboarded: false).decision == .remember)
  }

  @Test func anUpdateFromOneZeroShowsTheRelease() {
    #expect(updated.decision == .show(oneOne))
  }

  @Test func aSeenReleaseShowsNothing() {
    #expect(
      launch(AppVersion(1, 1), lastSeen: AppVersion(1, 1), onboarded: true).decision == .nothing)
  }

  @Test func aPatchAfterASeenReleaseOnlyRemembersIt() {
    let patch = launch(AppVersion(1, 1, 1), lastSeen: AppVersion(1, 1), onboarded: true)
    #expect(patch.decision == .remember)
  }

  @Test func aSkippedReleaseShowsOnlyTheNewest() {
    let skipped = launch(AppVersion(1, 2), lastSeen: nil, onboarded: true)
    #expect(skipped.decision == .show(oneTwo))
    let fromOneOne = launch(AppVersion(1, 2, 3), lastSeen: AppVersion(1, 1), onboarded: true)
    #expect(fromOneOne.decision == .show(oneTwo))
  }

  @Test func aReleaseNewerThanTheBuildIsNotShown() {
    let older = launch(AppVersion(1, 0, 4), lastSeen: nil, onboarded: true)
    #expect(older.decision == .remember)
  }

  @Test func aBuildWithoutAnEntryRemembersItsVersion() {
    let none = WhatsNewLaunch(
      current: AppVersion(1, 1), lastSeen: nil, onboarded: true, releases: [])
    #expect(none.decision == .remember)
  }
}

@Suite struct WhatsNewMachineTests {
  @Test func anUpdateWaitsForHomeThenShowsAndRemembersOnClose() {
    let (waiting, decided) = WhatsNewMachine.transition(.deciding, .launched(updated))
    #expect(waiting == .waiting(due))
    #expect(decided.isEmpty)
    #expect(waiting.isWaiting)
    #expect(waiting.shown == nil)

    let (showing, shown) = WhatsNewMachine.transition(waiting, .homeClear)
    #expect(showing == .showing(due))
    #expect(shown.isEmpty)
    #expect(showing.shown == oneOne)

    let (done, closed) = WhatsNewMachine.transition(showing, .closed)
    #expect(done == .done)
    #expect(closed == [.remember(AppVersion(1, 1))])
    #expect(done.shown == nil)
  }

  @Test func aFreshInstallIsDoneAndRemembered() {
    let fresh = launch(AppVersion(1, 1), lastSeen: nil, onboarded: false)
    #expect(
      WhatsNewMachine.transition(.deciding, .launched(fresh)) == (
        .done, [.remember(AppVersion(1, 1))]
      ))
  }

  @Test func aSeenReleaseIsDoneWithNothingToWrite() {
    let seen = launch(AppVersion(1, 1), lastSeen: AppVersion(1, 1), onboarded: true)
    #expect(WhatsNewMachine.transition(.deciding, .launched(seen)) == (.done, []))
  }

  @Test(arguments: rejected)
  func rejectedEventsChangeNothing(_ pair: Pair) {
    let (next, outputs) = WhatsNewMachine.transition(pair.state, pair.event)
    #expect(next == pair.state)
    #expect(outputs.isEmpty)
  }

  @Test func everyPairIsEitherAcceptedOrListedAsRejected() {
    let accepted = allStates.flatMap { state in allEvents.map { Pair(state: state, event: $0) } }
      .filter { pair in !rejected.contains(pair) }
    #expect(
      accepted == [
        Pair(state: .deciding, event: .launched(updated)),
        Pair(state: .waiting(due), event: .homeClear),
        Pair(state: .showing(due), event: .closed),
      ])
  }
}

struct Pair: Equatable, Sendable, CustomTestStringConvertible {
  let state: WhatsNewMachine.State
  let event: WhatsNewMachine.Event

  var testDescription: String { "\(state) + \(event)" }
}

private let rejected: [Pair] = [
  Pair(state: .deciding, event: .homeClear),
  Pair(state: .deciding, event: .closed),
  Pair(state: .waiting(due), event: .launched(updated)),
  Pair(state: .waiting(due), event: .closed),
  Pair(state: .showing(due), event: .launched(updated)),
  Pair(state: .showing(due), event: .homeClear),
  Pair(state: .done, event: .launched(updated)),
  Pair(state: .done, event: .homeClear),
  Pair(state: .done, event: .closed),
]
