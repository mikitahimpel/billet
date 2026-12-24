import Foundation
import Synchronization
import Testing
import Wire

@testable import WidgetOffersInterface

private let now = Date(timeIntervalSince1970: 1_798_653_600)
private let news = PartnerArrival(.drawing, at: now)
private let due = WidgetOfferMoment(
  paired: true, widgets: [], news: news, asked: false, accountStart: nil, otherOffer: false,
  now: now)
private let shown = WidgetOfferShown.partnerNews(.drawing)
private let done: Set<WidgetOffer> = [.partnerNews]

private typealias S = WidgetOfferMachine.State
private let allStates: [S] = [
  .watching(done: []), .offering(shown, done: done), .explaining(shown, done: done),
  .rested(done: done),
]
private let allEvents: [WidgetOfferMachine.Event] = [
  .homeSettled(due), .howToOpened, .dismissed, .howToClosed, .backgrounded,
]

struct OfferPair: Equatable, Sendable, CustomTestStringConvertible {
  let state: WidgetOfferMachine.State
  let event: WidgetOfferMachine.Event

  var testDescription: String { "\(state) + \(event)" }
}

private let rejected: [OfferPair] = [
  OfferPair(state: .watching(done: []), event: .howToOpened),
  OfferPair(state: .watching(done: []), event: .dismissed),
  OfferPair(state: .watching(done: []), event: .howToClosed),
  OfferPair(state: .watching(done: []), event: .backgrounded),
  OfferPair(state: .offering(shown, done: done), event: .homeSettled(due)),
  OfferPair(state: .offering(shown, done: done), event: .howToClosed),
  OfferPair(state: .explaining(shown, done: done), event: .homeSettled(due)),
  OfferPair(state: .explaining(shown, done: done), event: .howToOpened),
  OfferPair(state: .explaining(shown, done: done), event: .dismissed),
  OfferPair(state: .explaining(shown, done: done), event: .backgrounded),
  OfferPair(state: .rested(done: done), event: .homeSettled(due)),
  OfferPair(state: .rested(done: done), event: .howToOpened),
  OfferPair(state: .rested(done: done), event: .dismissed),
  OfferPair(state: .rested(done: done), event: .howToClosed),
]

@Suite struct WidgetOfferMachineTests {
  @Test func aDueOfferIsShownRememberedAndCounted() {
    let (next, outputs) = WidgetOfferMachine.transition(.watching(done: []), .homeSettled(due))
    #expect(next == .offering(shown, done: done))
    #expect(outputs == [.remember(done), .report(.tipShown, .partnerNews)])
    #expect(next.card == shown)
    #expect(next.howTo == nil)
  }

  @Test func nothingDueChangesNothing() {
    var quiet = due
    quiet.news = nil
    #expect(
      WidgetOfferMachine.transition(.watching(done: []), .homeSettled(quiet)) == (
        .watching(done: []), []
      ))
  }

  @Test func theCardOpensTheHowToWhichClosesIntoRest() {
    let (explaining, opened) = WidgetOfferMachine.transition(
      .offering(shown, done: done), .howToOpened)
    #expect(explaining == .explaining(shown, done: done))
    #expect(opened == [.report(.tipAction, .partnerNews)])
    #expect(explaining.howTo == shown)
    #expect(explaining.card == nil)

    let (rested, closed) = WidgetOfferMachine.transition(explaining, .howToClosed)
    #expect(rested == .rested(done: done))
    #expect(closed.isEmpty)
  }

  @Test func closingTheCardIsCounted() {
    #expect(
      WidgetOfferMachine.transition(.offering(shown, done: done), .dismissed) == (
        .rested(done: done), [.report(.tipDismissed, .partnerNews)]
      ))
  }

  @Test func leavingTheAppEndsTheOpen() {
    #expect(
      WidgetOfferMachine.transition(.offering(shown, done: done), .backgrounded) == (
        .watching(done: done), []
      ))
    #expect(
      WidgetOfferMachine.transition(.rested(done: done), .backgrounded) == (
        .watching(done: done), []
      ))
  }

  @Test func anOfferHoldsTheOpenUntilTheAppLeaves() {
    #expect(!S.watching(done: done).holdsTheOpen)
    #expect(S.offering(shown, done: done).holdsTheOpen)
    #expect(S.explaining(shown, done: done).holdsTheOpen)
    #expect(S.rested(done: done).holdsTheOpen)
  }

  @Test(arguments: rejected)
  func rejectedEventsChangeNothing(_ pair: OfferPair) {
    let (next, outputs) = WidgetOfferMachine.transition(pair.state, pair.event)
    #expect(next == pair.state)
    #expect(outputs.isEmpty)
  }

  @Test func everyPairIsEitherAcceptedOrListedAsRejected() {
    let accepted = allStates.flatMap { state in allEvents.map { OfferPair(state: state, event: $0) }
    }
    .filter { pair in !rejected.contains(pair) }
    #expect(
      accepted == [
        OfferPair(state: .watching(done: []), event: .homeSettled(due)),
        OfferPair(state: .offering(shown, done: done), event: .howToOpened),
        OfferPair(state: .offering(shown, done: done), event: .dismissed),
        OfferPair(state: .offering(shown, done: done), event: .backgrounded),
        OfferPair(state: .explaining(shown, done: done), event: .howToClosed),
        OfferPair(state: .rested(done: done), event: .backgrounded),
      ])
  }
}

/// A memory over a variable, and the events reported.
private final class Recorded: Sendable {
  let done: Mutex<Set<WidgetOffer>>
  let events = Mutex<[ClientEvent]>([])

  init(_ done: Set<WidgetOffer>) { self.done = Mutex(done) }

  var memory: WidgetOfferMemory {
    WidgetOfferMemory(
      load: { self.done.withLock { $0 } }, save: { saved in self.done.withLock { $0 = saved } })
  }
}

@MainActor @Suite struct WidgetOfferStoreTests {
  @Test func anOfferIsShownOnceAcrossLaunchesAndCounted() async {
    let recorded = Recorded([])
    let first = WidgetOfferStore.widgetOffers(memory: recorded.memory) { event in
      recorded.events.withLock { $0.append(event) }
    }
    first.send(.homeSettled(due))
    first.send(.howToOpened)
    first.send(.howToClosed)
    await first.settled()
    #expect(recorded.done.withLock { $0 } == [.partnerNews])
    // The store runs outputs concurrently, so the two may land in either order.
    let names = recorded.events.withLock { $0 }.map { "\($0.name.rawValue) \($0.detail ?? "")" }
    #expect(names.sorted() == ["TipAction widget-partner", "TipShown widget-partner"])

    let relaunched = WidgetOfferStore.widgetOffers(memory: recorded.memory) { _ in }
    relaunched.send(.homeSettled(due))
    #expect(relaunched.state == .watching(done: [.partnerNews]))
  }

  @Test func everyOfferIdIsAValidTipDetail() {
    for offer in WidgetOffer.allCases {
      #expect(ClientEvent(.tipShown, detail: offer.rawValue).problem == nil)
    }
  }
}
