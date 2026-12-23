import BilletKit
import Foundation
import Synchronization
import Testing

@testable import DrawInterface

typealias Primer = PushPrimerMachine

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let fed = Primer.Offer(partner: "Ilya", reason: .cared(deed: "Ilya fed Mochi"))
private let fresh = Primer.Moment(permission: .notDetermined, lastOffered: nil, now: now)

private let allStates: [Primer.State] = [.watching, .offering(fed), .asking, .done]
private let allEvents: [Primer.Event] = [
  .partnerActed(fed, fresh), .turnOnTapped, .notNowTapped, .answered(.allowed), .backgrounded,
]

@Suite struct PushPrimerRulesTests {
  @Test func aPhoneNeverAskedIsOffered() {
    #expect(Primer.mayOffer(fresh))
  }

  @Test(arguments: [Primer.Permission.denied, .allowed])
  func aDecidedPermissionIsNeverOffered(_ permission: Primer.Permission) {
    #expect(!Primer.mayOffer(Primer.Moment(permission: permission, lastOffered: nil, now: now)))
  }

  @Test func anOfferWithinTheCooldownWaits() {
    let last = now.addingTimeInterval(-Primer.cooldown + 60)
    let moment = Primer.Moment(permission: .notDetermined, lastOffered: last, now: now)
    #expect(!Primer.mayOffer(moment))
  }

  @Test func anOfferOnceTheCooldownIsOverShows() {
    let last = now.addingTimeInterval(-Primer.cooldown)
    #expect(Primer.mayOffer(Primer.Moment(permission: .notDetermined, lastOffered: last, now: now)))
  }
}

@Suite struct PushPrimerMachineTests {
  @Test func aPartnersActOffersTheCardAndRemembersIt() {
    let (state, outputs) = Primer.transition(.watching, .partnerActed(fed, fresh))
    #expect(state == .offering(fed))
    #expect(outputs == [.rememberOffer(now)])
  }

  @Test func anActWithinTheCooldownKeepsWatching() {
    let recent = Primer.Moment(
      permission: .notDetermined, lastOffered: now.addingTimeInterval(-3600), now: now)
    let (state, outputs) = Primer.transition(.watching, .partnerActed(fed, recent))
    #expect(state == .watching)
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [Primer.Permission.denied, .allowed])
  func anActAfterTheSystemAskedEndsIt(_ permission: Primer.Permission) {
    let decided = Primer.Moment(permission: permission, lastOffered: nil, now: now)
    let (state, outputs) = Primer.transition(.watching, .partnerActed(fed, decided))
    #expect(state == .done)
    #expect(outputs.isEmpty)
  }

  @Test func anActWhenAnotherCardHasTheOpenKeepsWatchingUncounted() {
    let taken = Primer.Moment(
      permission: .notDetermined, lastOffered: nil, now: now, slotFree: false)
    let (state, outputs) = Primer.transition(.watching, .partnerActed(fed, taken))
    #expect(state == .watching)
    #expect(outputs.isEmpty)
  }

  @Test func turnOnAsksTheSystem() {
    let (state, outputs) = Primer.transition(.offering(fed), .turnOnTapped)
    #expect(state == .asking)
    #expect(outputs == [.askSystem])
  }

  @Test(arguments: [Primer.Event.notNowTapped, .backgrounded])
  func notNowOrLeavingEndsIt(_ event: Primer.Event) {
    let (state, outputs) = Primer.transition(.offering(fed), event)
    #expect(state == .done)
    #expect(outputs.isEmpty)
  }

  @Test(arguments: [Primer.Permission.allowed, .denied, .notDetermined])
  func anyAnswerEndsIt(_ answer: Primer.Permission) {
    #expect(Primer.transition(.asking, .answered(answer)) == (.done, []))
  }

  /// Every pair the machine turns down: the state stays and nothing runs.
  static let rejected: [(Primer.State, Primer.Event)] =
    [
      (.watching, .turnOnTapped), (.watching, .notNowTapped), (.watching, .answered(.allowed)),
      (.watching, .backgrounded),
      (.offering(fed), .partnerActed(fed, fresh)), (.offering(fed), .answered(.allowed)),
      (.asking, .partnerActed(fed, fresh)), (.asking, .turnOnTapped), (.asking, .notNowTapped),
      (.asking, .backgrounded),
    ] + allEvents.map { (Primer.State.done, $0) }

  @Test(arguments: rejected)
  func rejectedEventsChangeNothing(_ state: Primer.State, _ event: Primer.Event) {
    let (next, outputs) = Primer.transition(state, event)
    #expect(next == state)
    #expect(outputs.isEmpty)
  }

  @Test func everyStateIsCovered() {
    #expect(Set(Self.rejected.map { "\($0.0)" }).count == allStates.count)
  }
}

@MainActor
@Suite struct PushPrimerStoreTests {
  @Test func aClosedGateSkipsTheOfferWithoutStampingAndALaterActShowsIt() async {
    let saved = Mutex<Date?>(nil)
    let memory = PushPrimerMemory(
      lastOffered: { saved.withLock { $0 } }, saveOffer: { date in saved.withLock { $0 = date } })
    let store = PushPrimerStore.pushPrimer(memory: memory, ask: { .allowed })
    store.partnerActed(fed, fresh, mayOffer: { false })
    await store.settled()
    #expect(store.state == .watching)
    #expect(saved.withLock { $0 } == nil)

    store.partnerActed(fed, fresh, mayOffer: { true })
    await store.settled()
    #expect(store.state.offer == fed)
    #expect(saved.withLock { $0 } == now)
  }

  @Test func theGateIsNotAskedWhenTheRulesSayNo() {
    let store = PushPrimerStore.pushPrimer(
      memory: PushPrimerMemory(lastOffered: { nil }, saveOffer: { _ in }), ask: { .allowed })
    var asked = false
    let denied = Primer.Moment(permission: .denied, lastOffered: nil, now: now)
    store.partnerActed(fed, denied) {
      asked = true
      return true
    }
    #expect(!asked)
    #expect(store.state == .done)
  }

  @Test func theStoreRemembersTheOfferAndAsksOnTurnOn() async {
    let saved = Mutex<Date?>(nil)
    let memory = PushPrimerMemory(
      lastOffered: { saved.withLock { $0 } }, saveOffer: { date in saved.withLock { $0 = date } })
    let store = PushPrimerStore.pushPrimer(memory: memory, ask: { .allowed })
    store.send(.partnerActed(fed, fresh))
    #expect(store.state.offer == fed)
    await store.settled()
    #expect(saved.withLock { $0 } == now)

    store.send(.turnOnTapped)
    await store.settled()
    #expect(store.state == .done)
  }
}
