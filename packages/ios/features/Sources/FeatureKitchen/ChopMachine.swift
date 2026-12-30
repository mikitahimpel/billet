import BilletKit

/// Chop: the finger swipes the knife down through the food wherever it likes. A cut close to a
/// dashed line cuts there and scores by how close; a cut far from every line still uncut is a
/// miss, and after `misses` of them the rest of the food is left in ragged pieces. Nothing is
/// timed: the player sets the pace.
public enum ChopMachine: Machine {
  public struct Board: Equatable, Sendable {
    /// Where the lines are, 0...1 across the food.
    public let lines: [Double]
    /// 0...100 for each line cut, by line.
    public internal(set) var cuts: [Int: Int] = [:]
    public internal(set) var misses = 0

    public init(lines: [Double]) {
      self.lines = lines
    }

    public var isDone: Bool { cuts.count == lines.count || misses >= ChopMachine.misses }

    /// The uncut line nearest `at`, the one a cut there would take.
    public func nearestOpen(to at: Double) -> Int? {
      lines.indices.filter { cuts[$0] == nil }.min {
        abs(lines[$0] - at) < abs(lines[$1] - at)
      }
    }

    var result: StepResult {
      let total = lines.indices.reduce(0) { $0 + (cuts[$1] ?? 0) }
      return StepResult(score: total / max(lines.count, 1))
    }
  }

  public enum State: Equatable, Sendable {
    case chopping(Board)
    case done(Board, StepResult)
  }

  public enum Event: Equatable, Sendable {
    /// The knife came down through the food here, 0...1 across it.
    case cut(at: Double)
  }

  public enum Output: Equatable, Sendable {
    case cut(line: Int, score: Int)
    case missed
    case finished(StepResult)
  }

  /// How far from a line a cut still takes it, in food widths.
  static let reach = 0.1
  static let misses = 3
  /// Points a cut at the very edge of `reach` loses against one on the line.
  static let edgeLoss = 60.0

  public static func start(pieces: Int) -> State {
    let count = max(pieces - 1, 1)
    let lines = (1...count).map { Double($0) / Double(count + 1) }
    return .chopping(Board(lines: lines))
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .done:
      return (state, [])
    case .chopping(let board):
      switch event {
      case .cut(let at):
        return cut(board, at: at)
      }
    }
  }

  private static func cut(_ before: Board, at: Double) -> (State, [Output]) {
    var board = before
    var outputs: [Output]
    if let line = board.nearestOpen(to: at), abs(board.lines[line] - at) <= reach {
      let off = abs(board.lines[line] - at) / reach
      let score = Int((100 - off * ChopMachine.edgeLoss).rounded())
      board.cuts[line] = score
      outputs = [.cut(line: line, score: score)]
    } else {
      board.misses += 1
      outputs = [.missed]
    }
    guard board.isDone else { return (.chopping(board), outputs) }
    outputs.append(.finished(board.result))
    return (.done(board, board.result), outputs)
  }
}
