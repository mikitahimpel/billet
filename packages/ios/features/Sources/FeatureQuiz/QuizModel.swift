import BilletKit
import Foundation
import Observation
import QuizInterface
import Transport
import Wire

/// The couple quiz for the Us card and its sheet. It asks the server for the catalog and the first
/// pack; a 404 keeps the quiz closed and nothing of it shows.
@MainActor
@Observable
public final class QuizModel {
  private let store: Store<QuizMachine>
  @ObservationIgnored private let events: EventReporter

  public var state: QuizMachine.State { store.state }

  public init(client: QuizClient, events: EventReporter = .none) {
    self.events = events
    store = Store<QuizMachine>(initial: .initial) { output in
      switch output {
      case .load: return await Self.load(client)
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
