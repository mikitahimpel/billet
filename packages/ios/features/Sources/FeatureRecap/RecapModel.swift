import BilletKit
import Foundation
import Observation
import RecapInterface
import Transport
import Wire

/// The weekly recap for the Us card and its sheet. It asks the server for the last week; a 404 or a
/// quiet week keeps the card hidden. `memory` keeps what the card last showed, so the next launch
/// draws it from the first frame; `reportedWeek` keeps the week `RecapShown` last went out for.
@MainActor
@Observable
public final class RecapModel {
  private let store: Store<RecapMachine>
  @ObservationIgnored private let events: EventReporter
  @ObservationIgnored private let memory: CardMemory
  @ObservationIgnored private let reportedWeek: LastKnown<String>
  /// Read once: what the card showed when the server last answered, before this launch.
  @ObservationIgnored private let recall: CardRecall?

  public var state: RecapMachine.State { store.state }

  public init(
    client: RecapClient, events: EventReporter = .none, memory: CardMemory = .none,
    reportedWeek: LastKnown<String> = .none
  ) {
    self.events = events
    self.memory = memory
    self.reportedWeek = reportedWeek
    recall = memory.load()
    store = Store<RecapMachine>(initial: .initial) { output in
      switch output {
      case .load:
        let event = await Self.load(client)
        switch event {
        case .closed, .loaded(.quiet): memory.save(.hidden)
        case .appeared, .loaded(.ready), .loadFailed: break
        }
        return event
      }
    }
  }

  public func send(_ event: RecapMachine.Event) {
    store.send(event)
  }

  /// What the card draws now; `live` is its words once the server has answered.
  public func face(live: CardWords?) -> CardFace {
    CardFace.decide(
      live: live, closed: state == .closed, failed: state == .failed, recall: recall)
  }

  /// Keeps the card's words for the next launch, and counts a week's card once per phone.
  public func remember(_ face: CardFace) {
    if let recall = face.recall { memory.save(recall) }
    guard case .live = face, let week = state.shown?.week, reportedWeek.load() != week.first
    else { return }
    reportedWeek.save(week.first)
    events(.recapShown)
  }

  /// The sheet came up.
  public func opened() {
    events(.recapOpened)
  }

  public func settled() async {
    await store.settled()
  }

  private nonisolated static func load(_ client: RecapClient) async -> RecapMachine.Event {
    do throws(TransportError) {
      guard let week = try await client.week() else { return .closed }
      return .loaded(week)
    } catch {
      return .loadFailed
    }
  }
}
