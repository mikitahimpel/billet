import BilletKit
import Foundation
import Observation
import TiersInterface
import Transport
import Wire

/// Tier lists for the Us card, the play place and the sheet. It asks the server for the pair's
/// games; a 404 keeps tier lists closed and nothing of them shows.
@MainActor
@Observable
public final class TiersModel {
  private let store: Store<TiersMachine>
  @ObservationIgnored private let events: EventReporter

  public var state: TiersMachine.State { store.state }

  public init(client: TiersClient, events: EventReporter = .none) {
    self.events = events
    store = Store<TiersMachine>(initial: .initial) { output in
      switch output {
      case .load:
        return await Self.load(client)
      case .start(let slug):
        do throws(TransportError) {
          let game = try await client.start(slug)
          await events(TiersEvents.gameStarted, detail: slug)
          return .started(game)
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .save(let request):
        do throws(TransportError) {
          let game = try await client.save(request)
          await events(TiersEvents.ranked, detail: ClientEvent.detail(from: game.theme.ref))
          return .saved(game)
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .game(let id):
        do throws(TransportError) {
          return .gameLoaded(try await client.game(id))
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .drop(let id):
        do throws(TransportError) {
          return .dropped(try await client.drop(id))
        } catch {
          return .sendFailed(Self.failure(error))
        }
      }
    }
  }

  public func send(_ event: TiersMachine.Event) {
    switch event {
    case .opened:
      events(TiersEvents.opened)
    case .guessesDone:
      if case .guessing(_, _, let guesses) = state.shown?.screen, !guesses.isEmpty {
        events(TiersEvents.guessed)
      }
    case .appeared, .loaded, .closed, .loadFailed, .newGameTapped, .themeChosen, .started,
      .rankTapped, .board, .rankingDone, .guessed, .guessesSkipped, .saved, .changeListTapped,
      .pastTapped, .gameLoaded, .dropTapped, .dropped, .backTapped, .dismissed, .sendFailed:
      break
    }
    store.send(event)
  }

  /// Both lists came on screen side by side.
  public func sideBySideOpened() {
    events(TiersEvents.sideBySideOpened)
  }

  public func settled() async {
    await store.settled()
  }

  private nonisolated static func load(_ client: TiersClient) async -> TiersMachine.Event {
    do throws(TransportError) {
      guard let home = try await client.home() else { return .closed }
      return .loaded(home)
    } catch {
      return TiersClient.isNotFound(error) ? .closed : .loadFailed
    }
  }

  /// A 409 (the game opened or another is going on) and a 403 (Plus) both arrive as
  /// `invalidRequest`, whose status the transport doesn't keep; reading again shows which.
  private nonisolated static func failure(_ error: TransportError) -> TiersFailure {
    switch error {
    case .api(.invalidRequest), .status(409): .stale
    case .status(403): .needsPlus
    case .network, .api, .status, .maintenance, .encoding, .decoding: .unavailable
    }
  }
}
