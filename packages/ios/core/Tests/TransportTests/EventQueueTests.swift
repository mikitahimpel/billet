import Foundation
import Synchronization
import Testing
import Wire

@testable import Transport

@MainActor
@Suite struct EventQueueTests {
  /// Answers each batch with the next of `answers`, then with success, and keeps every batch.
  final class Server: Sendable {
    let batches = Mutex<[[ClientEvent]]>([])
    let answers: Mutex<[TransportError?]>

    init(_ answers: [TransportError?] = []) {
      self.answers = Mutex(answers)
    }

    var send: @Sendable ([ClientEvent]) async throws(TransportError) -> Void {
      { (batch) async throws(TransportError) in
        self.batches.withLock { $0.append(batch) }
        let answer = self.answers.withLock { $0.isEmpty ? nil : $0.removeFirst() }
        if let answer { throw answer }
      }
    }
  }

  /// Holds the first batch until ``answer()``, so a test can record while it is in flight.
  final class SlowServer: Sendable {
    let batches = Mutex<[[ClientEvent]]>([])
    private let waiting = Mutex<CheckedContinuation<Void, Never>?>(nil)

    var send: @Sendable ([ClientEvent]) async throws(TransportError) -> Void {
      { (batch) async throws(TransportError) in
        let first = self.batches.withLock { batches in
          batches.append(batch)
          return batches.count == 1
        }
        guard first else { return }
        await withCheckedContinuation { continuation in
          self.waiting.withLock { $0 = continuation }
        }
      }
    }

    var isHolding: Bool { waiting.withLock { $0 != nil } }

    func answer() {
      let continuation = waiting.withLock { waiting in
        defer { waiting = nil }
        return waiting
      }
      continuation?.resume()
    }
  }

  final class Saved {
    var events: [ClientEvent] = []
  }

  /// The events as features record them, without the ids the queue gives.
  private func bare(_ events: [ClientEvent]) -> [ClientEvent] {
    events.map { ClientEvent($0.name, detail: $0.detail, value: $0.value) }
  }

  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  private func queue(_ server: Server, saved: Saved = Saved(), from: [ClientEvent] = [])
    -> EventQueue
  {
    EventQueue(saved: from, delay: .seconds(3600), send: server.send) { saved.events = $0 }
  }

  @Test func eventsAreSentTwentyToARequest() async {
    let server = Server()
    let saved = Saved()
    let events = queue(server, saved: saved)
    for _ in 0..<45 { events.reporter(.catPetted) }
    await events.flush()
    #expect(server.batches.withLock { $0.map(\.count) } == [20, 20, 5])
    #expect(events.pending.isEmpty)
    #expect(saved.events.isEmpty)
  }

  @Test func theOldestAreDroppedPastAHundred() {
    let saved = Saved()
    let events = queue(Server(), saved: saved)
    events.reporter(.shopOpened)
    for _ in 0..<EventQueue.capacity { events.reporter(.catPetted) }
    #expect(events.pending.count == EventQueue.capacity)
    #expect(!bare(events.pending).contains(ClientEvent(.shopOpened)))
    #expect(saved.events == events.pending)
  }

  @Test func eachEventIsGivenItsOwnIDAndKeepsItWhenSaved() {
    let saved = Saved()
    let events = queue(Server(), saved: saved)
    events.reporter(.catPetted)
    events.reporter(.catPetted)
    let ids = events.pending.compactMap(\.id)
    #expect(ids.count == 2)
    #expect(Set(ids).count == 2)
    #expect(saved.events.map(\.id) == events.pending.map(\.id))
  }

  @Test func aFailedRequestKeepsItsEventsAndSendsTheSameIDsAgain() async {
    let server = Server([.network("offline")])
    let events = queue(server)
    events.reporter(.catFed, detail: "treat")
    await events.flush()
    #expect(bare(events.pending) == [ClientEvent(.catFed, detail: "treat")])
    await events.flush()
    #expect(events.pending.isEmpty)
    let batches = server.batches.withLock { $0 }
    #expect(batches.count == 2)
    #expect(batches[0].map(\.id) == batches[1].map(\.id))
  }

  @Test func aRefusedBatchIsDroppedRatherThanRetried() async {
    let server = Server([.api(.invalidRequest)])
    let events = queue(server)
    events.reporter(.catPetted)
    await events.flush()
    #expect(events.pending.isEmpty)
  }

  @Test func aRefusalDropsOnlyItsBatchAndTheRestAreSent() async {
    let server = Server([.status(400)])
    let events = queue(server)
    for _ in 0..<25 { events.reporter(.catPetted) }
    await events.flush()
    #expect(server.batches.withLock { $0.map(\.count) } == [20, 5])
    #expect(events.pending.isEmpty)
  }

  @Test func eventsRecordedWhileABatchIsInFlightAreKept() async {
    let server = SlowServer()
    let events = EventQueue(saved: [], delay: .seconds(3600), send: server.send) { _ in }
    events.reporter(.catPetted)
    let flushing = Task { await events.flush() }
    await waitUntil { server.isHolding }
    events.reporter(.shopOpened)
    server.answer()
    await flushing.value
    #expect(server.batches.withLock { $0.map { bare($0) } }.last == [ClientEvent(.shopOpened)])
    #expect(events.pending.isEmpty)
  }

  @Test func aTrimWhileABatchIsInFlightDropsNoUnsentEvent() async {
    let server = SlowServer()
    let events = EventQueue(saved: [], delay: .seconds(3600), send: server.send) { _ in }
    for _ in 0..<20 { events.reporter(.catPetted) }
    let flushing = Task { await events.flush() }
    await waitUntil { server.isHolding }
    // A full queue of new events pushes the in-flight batch out of `pending`.
    for _ in 0..<EventQueue.capacity { events.reporter(.shopOpened) }
    let unsent = events.pending.map(\.id)
    server.answer()
    await flushing.value
    let batches = server.batches.withLock { $0 }
    #expect(batches.count == 1 + EventQueue.capacity / ReportEventsRequest.maxEvents)
    #expect(batches.dropFirst().flatMap { $0.map(\.id) } == unsent)
    #expect(events.pending.isEmpty)
  }

  @Test func waitingEventsSurviveARelaunch() async {
    let server = Server()
    let events = queue(server, from: [ClientEvent(.shopOpened)])
    await events.flush()
    #expect(server.batches.withLock { $0.map { bare($0) } } == [[ClientEvent(.shopOpened)]])
  }

  @Test func anEventSavedWithoutAnIDIsGivenOneAndOneSavedWithAnIDKeepsIt() async throws {
    let id = try #require(UUID(uuidString: "1B4E28BA-2FA1-41D2-883F-0016D3CCA427"))
    let events = queue(
      Server(), from: [ClientEvent(.shopOpened), ClientEvent(.catPetted).identified(id)])
    #expect(events.pending[0].id != nil)
    #expect(events.pending[1].id == id)
  }

  @Test(arguments: [
    ClientEvent(.shopItemViewed, detail: "my secret note"),
    ClientEvent(.shopItemViewed, detail: "Мой кот"),
    ClientEvent(.shopItemViewed, detail: "a@b.com"),
    ClientEvent(.shopItemViewed),
    ClientEvent(.catPetted, detail: "lamp"),
    ClientEvent(.catFed, detail: "cake"),
    ClientEvent(.shopOpened, value: 3),
    ClientEvent(.shopItemBought, detail: "lamp", value: -1),
  ])
  func anEventOutsideItsRuleNeverLeavesThePhone(_ event: ClientEvent) async {
    let server = Server()
    let events = queue(server, from: [event])
    events.reporter(event)
    await events.flush()
    #expect(events.pending.isEmpty)
    #expect(server.batches.withLock { $0.isEmpty })
  }

  @Test func forgettingDropsWhatWasWaiting() {
    let saved = Saved()
    let events = queue(Server([.network("offline")]), saved: saved)
    events.reporter(.catPetted)
    events.forget()
    #expect(events.pending.isEmpty)
    #expect(saved.events.isEmpty)
  }

  @Test func recordingSendsByItselfAfterTheDelay() async {
    let server = Server()
    let events = EventQueue(saved: [], delay: .milliseconds(10), send: server.send) { _ in }
    events.reporter(.profileOpened)
    for _ in 0..<200 where server.batches.withLock({ $0.isEmpty }) {
      try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(server.batches.withLock { $0.map { bare($0) } } == [[ClientEvent(.profileOpened)]])
  }
}
