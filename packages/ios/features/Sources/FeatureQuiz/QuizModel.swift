import BilletKit
import Foundation
import Observation
import QuizInterface
import Transport
import Wire

/// The couple quiz for the Us card and its sheet. It asks the server for the catalog and the first
/// pack; a 404 keeps the quiz closed and nothing of it shows. `memory` keeps what the card last
/// showed, so the next launch draws it from the first frame.
@MainActor
@Observable
public final class QuizModel {
  private let store: Store<QuizMachine>
  @ObservationIgnored private let events: EventReporter
  @ObservationIgnored private let memory: CardMemory
  /// Read once: what the card showed when the server last answered, before this launch.
  @ObservationIgnored private let recall: CardRecall?

  public var state: QuizMachine.State { store.state }

  public init(client: QuizClient, events: EventReporter = .none, memory: CardMemory = .none) {
    self.events = events
    self.memory = memory
    recall = memory.load()
    store = Store<QuizMachine>(initial: .initial) { output in
      switch output {
      case .load:
        let event = await Self.load(client)
        if event == .closed { memory.save(.hidden) }
        return event
      case .save(let request):
        do throws(TransportError) {
          let pack = try await client.save(request)
          await events(.quizFinished, detail: request.pack)
          return .saved(pack)
        } catch {
          return .saveFailed(Self.failure(error))
        }
      case .restart(let pack):
        do throws(TransportError) {
          return .restarted(try await client.restart(pack))
        } catch {
          return .restartFailed(Self.failure(error))
        }
      }
    }
  }

  public func send(_ event: QuizMachine.Event) {
    if event == .startTapped, case .loaded(let loaded) = state, !loaded.pack.locked {
      events(.quizStarted, detail: loaded.pack.quiz.slug)
    }
    store.send(event)
  }

  /// What the card draws now; `live` is its words once the server has answered.
  public func face(live: CardWords?) -> CardFace {
    let closed = state == .closed
    let failed = state == .failed
    return CardFace.decide(live: live, closed: closed, failed: failed, recall: recall)
  }

  /// Keeps the card's words for the next launch.
  public func remember(_ face: CardFace) {
    guard let recall = face.recall else { return }
    memory.save(recall)
  }

  /// A part of the results came on screen.
  public func opened(_ part: QuizReportPart) {
    events(.reportOpened, detail: part.rawValue)
  }

  public func settled() async {
    await store.settled()
  }

  private nonisolated static func load(_ client: QuizClient) async -> QuizMachine.Event {
    do throws(TransportError) {
      guard let catalog = try await client.catalog(), let first = catalog.packs.first else {
        return .closed
      }
      return .loaded(catalog, try await client.pack(first.slug))
    } catch {
      return QuizClient.isNotFound(error) ? .closed : .loadFailed
    }
  }

  /// A 409 (locked, or an older version) and a 403 (a Plus pack) both arrive as `invalidRequest`,
  /// whose status the transport doesn't keep; reading the pack again shows which it was.
  private nonisolated static func failure(_ error: TransportError) -> QuizFailure {
    switch error {
    case .api(.invalidRequest), .status(409): .stale
    case .status(403): .needsPlus
    default: .unavailable
    }
  }
}

/// The part of the couple quiz's results that `ReportOpened` names.
public enum QuizReportPart: String, Sendable {
  case sideBySide = "side-by-side"
  case reading
}
