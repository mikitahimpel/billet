import BilletKit
import Foundation
import Observation
import PuzzlesInterface

public typealias SudokuStore = Store<SudokuMachine>
public typealias ShelfStore = Store<ShelfMachine>
public typealias KeysStore = Store<KeysMachine>
public typealias CheckersStore = Store<CheckersMachine>

/// The last thing a game asked the phone to make felt, numbered so the same feel twice in a row
/// still triggers a view's `.haptic`.
@MainActor
@Observable
public final class PuzzleFeel<Feel: Equatable & Sendable> {
  public private(set) var last: Feel?
  public private(set) var count = 0

  public init() {}

  func felt(_ feel: Feel) {
    last = feel
    count += 1
  }
}

extension Store where M == SudokuMachine {
  /// Puzzles are made off the main thread: the hardest can take a moment to carve.
  @MainActor
  public static func sudoku(
    _ client: PuzzleClient, feel: PuzzleFeel<SudokuMachine.Feel>
  ) -> SudokuStore {
    SudokuStore(initial: .closed) { output in
      switch output {
      case .fetch:
        switch await client.fetch(.sudoku) {
        case .success(let round): return .fetched(round)
        case .failure: return .fetchFailed
        }
      case .make(let seed, let level):
        let puzzle = await Task.detached(priority: .userInitiated) {
          SudokuPuzzle.make(seed: seed, level: level)
        }.value
        return .made(puzzle)
      case .send(let round, let move):
        guard let kept = await client.send(.sudoku, round, move, false) else { return .sendFailed }
        return .kept(kept)
      case .cursor(let round, let cursor):
        await client.cursor(.sudoku, round, cursor)
        return nil
      case .felt(let felt):
        await feel.felt(felt)
        return nil
      }
    }
  }
}

extension Store where M == ShelfMachine {
  @MainActor
  public static func shelf(
    _ client: PuzzleClient, feel: PuzzleFeel<ShelfMachine.Feel>
  ) -> ShelfStore {
    ShelfStore(initial: .closed) { output in
      switch output {
      case .fetch:
        switch await client.fetch(.shelf) {
        case .success(let round): return .fetched(round)
        case .failure: return .fetchFailed
        }
      case .send(let round, let move):
        guard let kept = await client.send(.shelf, round, move, false) else { return .sendFailed }
        return .kept(kept)
      case .cursor(let round, let cursor):
        await client.cursor(.shelf, round, cursor)
        return nil
      case .felt(let felt):
        await feel.felt(felt)
        return nil
      }
    }
  }
}

extension Store where M == KeysMachine {
  @MainActor
  public static func keys(_ client: PuzzleClient, feel: PuzzleFeel<KeysMachine.Feel>) -> KeysStore {
    KeysStore(initial: .closed) { output in
      switch output {
      case .fetch:
        switch await client.fetch(.keys) {
        case .success(let round): return .fetched(round)
        case .failure: return .fetchFailed
        }
      case .send(let round, let move):
        guard let kept = await client.send(.keys, round, move, false) else { return .sendFailed }
        return .kept(kept)
      case .cursor(let round, let cursor):
        await client.cursor(.keys, round, cursor)
        return nil
      case .felt(let felt):
        await feel.felt(felt)
        return nil
      }
    }
  }
}

extension Store where M == CheckersMachine {
  @MainActor
  public static func checkers(
    _ client: PuzzleClient, feel: PuzzleFeel<CheckersMachine.Feel>
  ) -> CheckersStore {
    CheckersStore(initial: .closed) { output in
      switch output {
      case .fetch:
        switch await client.fetch(.checkers) {
        case .success(let round): return .fetched(round)
        case .failure: return .fetchFailed
        }
      case .send(let round, let move, let handsOver):
        let kept = await client.send(.checkers, round, move, handsOver)
        guard let kept else { return .sendFailed }
        return .kept(kept)
      case .cursor(let round, let cursor):
        await client.cursor(.checkers, round, cursor)
        return nil
      case .felt(let felt):
        await feel.felt(felt)
        return nil
      }
    }
  }
}

/// A fresh salt for a sitting's move ids: eight lowercase hex digits.
public func puzzleSalt() -> String {
  let value = UInt32.random(in: .min ... .max)
  let hex = String(value, radix: 16)
  return String(repeating: "0", count: 8 - hex.count) + hex
}
