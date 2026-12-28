import BilletKit

/// Chop: a knife sweeps to and fro over the food; a tap brings it down. A tap close to a dashed
/// line cuts there and scores by how close; a tap far from every line uncut is a miss, and after
/// `misses` of them the rest of the food is left in ragged pieces. Nothing is timed but the sweep.
public enum ChopMachine: Machine {
  public struct Board: Equatable, Sendable {
    /// Where the lines are, 0...1 across the food.
    public let lines: [Double]
    /// 0...100 for each line cut, by line.
    public internal(set) var cuts: [Int: Int] = [:]
    public internal(set) var misses = 0
    /// The knife, 0...1 across, and which way it goes.
    public internal(set) var knife = 0.0
    public internal(set) var rightward = true

    public init(lines: [Double]) {
      self.lines = lines
    }

    public var isDone: Bool { cuts.count == lines.count || misses >= ChopMachine.misses }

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
    case tick(Double)
    case tap
  }

  public enum Output: Equatable, Sendable {
    case cut(line: Int, score: Int)
    case missed
    case finished(StepResult)
  }

  /// Sweeps across the food a second.
  static let speed = 0.9
  /// How far from a line a tap still cuts it, in food widths.
  static let reach = 0.08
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
    case .chopping(var board):
      switch event {
      case .tick(let dt):
        sweep(&board, dt)
        return (.chopping(board), [])
      case .tap:
        return cut(board)
      }
    }
  }

  private static func sweep(_ board: inout Board, _ dt: Double) {
    let step = speed * max(dt, 0)
    board.knife += board.rightward ? step : -step
    if board.knife >= 1 {
      board.knife = 2 - board.knife
      board.rightward = false
    }
    if board.knife <= 0 {
      board.knife = -board.knife
      board.rightward = true
    }
    board.knife = min(max(board.knife, 0), 1)
  }

  private static func cut(_ before: Board) -> (State, [Output]) {
    var board = before
    let open = board.lines.indices.filter { board.cuts[$0] == nil }
    let nearest = open.min {
      abs(board.lines[$0] - board.knife) < abs(board.lines[$1] - board.knife)
    }
    var outputs: [Output]
    if let line = nearest, abs(board.lines[line] - board.knife) <= reach {
      let off = abs(board.lines[line] - board.knife) / reach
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
