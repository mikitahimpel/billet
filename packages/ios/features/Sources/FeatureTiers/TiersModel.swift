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
  @ObservationIgnored private let client: TiersClient
  /// The pair's card photos, by media key, once read.
  public private(set) var photos: [String: Data] = [:]
  @ObservationIgnored private var reading: Set<String> = []

  @ObservationIgnored private let memory: CardMemory
  /// The board being ranked, kept after every move so a quit before "Done" loses no card. One game
  /// is open at a time, so one draft is enough; a sent list starts its board full and ignores it.
  @ObservationIgnored private let drafts: LastKnown<RankingDraft>
  /// Read once: what the card showed when the server last answered, before this launch.
  @ObservationIgnored private let recall: CardRecall?

  public var state: TiersMachine.State { store.state }

  /// `memory` keeps what the card last showed, so the next launch draws it from the first frame.
  public init(
    client: TiersClient, events: EventReporter = .none, memory: CardMemory = .none,
    drafts: LastKnown<RankingDraft> = .none
  ) {
    self.events = events
    self.client = client
    self.memory = memory
    self.drafts = drafts
    recall = memory.load()
    store = Store<TiersMachine>(initial: .initial) { output in
      switch output {
      case .load:
        let event = await Self.load(client)
        if event == .closed { memory.save(.hidden) }
        return event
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
      case .library:
        do throws(TransportError) {
          return .libraryLoaded(try await client.library())
        } catch {
          return .libraryFailed
        }
      case .upload(let card, let data):
        do throws(TransportError) {
          return .photoUploaded(card: card, key: try await client.upload(data))
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .saveTheme(let request):
        do throws(TransportError) {
          let home = try await client.saveTheme(request)
          if request.id == nil {
            await events(TiersEvents.themeMade, detail: request.from.rawValue)
          }
          return .themeSaved(home)
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .deleteTheme(let id):
        do throws(TransportError) {
          return .themeSaved(try await client.deleteTheme(id))
        } catch {
          return .sendFailed(Self.failure(error))
        }
      case .saveTogether(let request):
        do throws(TransportError) {
          let game = try await client.saveTogether(request)
          if request.version == 0 { await events(TiersEvents.togetherMade) }
          return .togetherSaved(game)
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
      .pastTapped, .gameLoaded, .dropTapped, .dropped, .ownThemeTapped, .libraryLoaded,
      .libraryFailed, .templateChosen, .draft, .photoPicked, .photoUploaded, .saveThemeTapped,
      .themeSaved, .deleteThemeTapped, .togetherTapped, .togetherSaveTapped, .togetherSaved,
      .backTapped, .dismissed, .sendFailed, .draftRestored:
      break
    }
    store.send(event)
    if case .board = event, let draft = RankingDraft.of(state.shown?.screen) {
      drafts.save(draft)
    }
  }

  /// The rank page came up: lay this phone's kept places on a board still empty after a quit.
  public func restoreDraft() {
    guard let draft = drafts.load() else { return }
    store.send(.draftRestored(draft))
  }

  /// Both lists came on screen side by side.
  public func sideBySideOpened() {
    events(TiersEvents.sideBySideOpened)
  }

  /// Reads a card photo once; a failed read leaves the card's word alone and tries again later.
  public func readPhoto(_ key: String) async {
    guard photos[key] == nil, !reading.contains(key) else { return }
    reading.insert(key)
    defer { reading.remove(key) }
    do throws(TransportError) {
      photos[key] = try await client.image(key)
    } catch {
      return
    }
  }

  public func settled() async {
    await store.settled()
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
