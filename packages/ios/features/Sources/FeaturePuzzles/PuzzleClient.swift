import Foundation
import PuzzlesInterface
import Transport
import Wire

/// The pair's room as a puzzle needs it: read the game's round, keep one move, say where this
/// phone's finger is. A failure is nil; the machine keeps the move and sends it again later.
public struct PuzzleClient: Sendable {
  /// The game's current round; `.failure` when the room did not answer.
  public var fetch: @Sendable (PuzzleGame) async -> Result<PuzzleRound?, PuzzleUnreachable>
  /// `handsOver`: the move ends this phone's turn in a game played by turns.
  public var send:
    @Sendable (PuzzleGame, _ round: String, PuzzleMove, _ handsOver: Bool) async -> PuzzleRound?
  public var cursor: @Sendable (PuzzleGame, _ round: String, PuzzleCursor) async -> Void

  public init(
    fetch: @escaping @Sendable (PuzzleGame) async -> Result<PuzzleRound?, PuzzleUnreachable>,
    send: @escaping @Sendable (PuzzleGame, String, PuzzleMove, Bool) async -> PuzzleRound?,
    cursor: @escaping @Sendable (PuzzleGame, String, PuzzleCursor) async -> Void
  ) {
    self.fetch = fetch
    self.send = send
    self.cursor = cursor
  }

  /// Over the API, with the cursor on the room's socket.
  public static func live(
    _ api: APIClient, socket: @escaping @Sendable (ClientMessage) async -> Void
  ) -> PuzzleClient {
    PuzzleClient(
      fetch: { game in
        do {
          let rounds = try await api.pairGames().rounds
          return .success(rounds.first { $0.game.puzzle == game }?.puzzle)
        } catch {
          return .failure(PuzzleUnreachable())
        }
      },
      send: { game, round, move, handsOver in
        let request = PairGameMoveRequest(
          game: game, round: round, move: move, handsOver: handsOver)
        guard let request else { return nil }
        return try? await api.movePairGame(request).puzzle
      },
      cursor: { game, round, cursor in
        guard let id = PairGameRoundId(rawValue: round) else { return }
        await socket(.gameCursor(game: game.wire, round: id, at: cursor.wire))
      })
  }

  /// On this phone alone, for a build or an account without a partner: the rounds live in
  /// `rounds`, numbered here as the room would.
  public static func local(_ rounds: LocalPuzzleRounds) -> PuzzleClient {
    PuzzleClient(
      fetch: { .success(await rounds.round(of: $0)) },
      send: { game, round, move, _ in await rounds.keep(move, in: round, of: game) },
      cursor: { _, _, _ in })
  }
}

public struct PuzzleUnreachable: Error, Equatable, Sendable {
  public init() {}
}

/// Rounds kept on this phone, one per game, the way the room keeps them: a start opens a new
/// round in place of the old, any other move joins the current one.
public actor LocalPuzzleRounds {
  /// The one player of a phone without a partner.
  public static let me = "me"

  private var rounds: [PuzzleGame: PuzzleRound]
  private let save: @Sendable ([PuzzleGame: PuzzleRound]) -> Void

  public init(
    saved: [PuzzleGame: PuzzleRound] = [:],
    save: @escaping @Sendable ([PuzzleGame: PuzzleRound]) -> Void = { _ in }
  ) {
    rounds = saved
    self.save = save
  }

  public func round(of game: PuzzleGame) -> PuzzleRound? { rounds[game] }

  public func keep(_ move: PuzzleMove, in round: String, of game: PuzzleGame) -> PuzzleRound? {
    let current = rounds[game]
    let moves: [PuzzleMove]
    if move.kind == .start, current?.id != round {
      moves = [numbered(move, 1)]
    } else if let current, current.id == round {
      guard !current.moves.contains(where: { $0.id == move.id && $0.by == move.by }) else {
        return current
      }
      moves = current.moves + [numbered(move, (current.moves.last?.n ?? 0) + 1)]
    } else {
      return current
    }
    let kept = PuzzleRound(game: game, id: round, moves: moves)
    rounds[game] = kept
    save(rounds)
    return kept
  }

  private func numbered(_ move: PuzzleMove, _ n: Int) -> PuzzleMove {
    PuzzleMove(id: move.id, n: n, by: move.by, kind: move.kind, args: move.args)
  }
}

// MARK: - Wire

extension PuzzleGame {
  public var wire: PairGameKind {
    switch self {
    case .sudoku: .sudoku
    case .shelf: .shelf
    case .keys: .keys
    case .checkers: .checkers
    case .kitchen: .kitchen
    }
  }
}

extension PairGameKind {
  public var puzzle: PuzzleGame {
    switch self {
    case .sudoku: .sudoku
    case .shelf: .shelf
    case .keys: .keys
    case .checkers: .checkers
    case .kitchen: .kitchen
    }
  }
}

extension PuzzleMove.Kind {
  var wire: PairGameMoveKind {
    switch self {
    case .start: .start
    case .set: .set
    case .clear: .clear
    case .mark: .mark
    case .unmark: .unmark
    case .place: .place
    case .lift: .lift
    }
  }
}

extension PairGameMoveKind {
  var puzzle: PuzzleMove.Kind {
    switch self {
    case .start: .start
    case .set: .set
    case .clear: .clear
    case .mark: .mark
    case .unmark: .unmark
    case .place: .place
    case .lift: .lift
    }
  }
}

extension PairGameMove {
  public var puzzle: PuzzleMove {
    PuzzleMove(id: id.rawValue, n: n, by: by.rawValue, kind: kind.puzzle, args: args)
  }
}

extension PairGameRound {
  public var puzzle: PuzzleRound {
    PuzzleRound(game: game.puzzle, id: round.rawValue, moves: moves.map(\.puzzle))
  }
}

extension PairGameMoveRequest {
  init?(game: PuzzleGame, round: String, move: PuzzleMove, handsOver: Bool) {
    guard let roundID = PairGameRoundId(rawValue: round),
      let moveID = PairGameMoveId(rawValue: move.id)
    else { return nil }
    self.init(
      game: game.wire, round: roundID, id: moveID, kind: move.kind.wire, args: move.args,
      handsOver: handsOver ? true : nil)
  }
}
