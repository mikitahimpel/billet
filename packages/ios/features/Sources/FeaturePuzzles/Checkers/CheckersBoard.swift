/// The two sides. Dark moves first and starts on the three rows nearest row 7.
public enum CheckersSide: Int, CaseIterable, Equatable, Sendable {
  case dark, light

  public var other: CheckersSide {
    switch self {
    case .dark: .light
    case .light: .dark
    }
  }

  /// The way a man of this side walks, in rows.
  var forward: Int {
    switch self {
    case .dark: -1
    case .light: 1
    }
  }

  /// The far row, where a man of this side is crowned.
  var crowningRow: Int {
    switch self {
    case .dark: 0
    case .light: CheckersBoard.size - 1
    }
  }
}

public struct CheckersPiece: Equatable, Sendable {
  public let side: CheckersSide
  public let king: Bool

  public init(side: CheckersSide, king: Bool = false) {
    self.side = side
    self.king = king
  }
}

/// One step of a piece: a slide to a neighbouring square, or a jump over one piece of the other
/// side. A turn with several captures is several jumps by the same piece.
public struct CheckersStep: Hashable, Sendable {
  public let from: Int
  public let to: Int

  public init(from: Int, to: Int) {
    self.from = from
    self.to = to
  }

  /// The square jumped over; nil for a slide.
  public var captured: Int? {
    let rows = to / CheckersBoard.size - from / CheckersBoard.size
    guard abs(rows) == 2 else { return nil }
    return (from + to) / 2
  }
}

public enum CheckersOutcome: Equatable, Sendable {
  /// The other side has no piece left or no step to make.
  case won(CheckersSide)
  /// Forty turns each went by without a capture or a man moving.
  case drawn
}

/// English draughts (the World Checkers Draughts Federation rules), on the 32 dark squares of an
/// 8 × 8 board. Squares are numbered 0 to 63 in reading order from the top left; a square is dark
/// when its row and column add up to an odd number.
///
/// - Men step one square diagonally forward and capture forward only. Kings step one square and
///   capture in all four diagonal directions; nothing flies.
/// - A capture is compulsory. Any capture may be chosen, not only the longest, but once a piece
///   starts capturing it goes on while it can.
/// - A man that reaches the far row is crowned, and that ends the turn.
/// - A side with no piece left or no step to make has lost. Eighty turns in a row (forty each)
///   without a capture or a man moving is a draw.
public struct CheckersBoard: Equatable, Sendable {
  public static let size = 8
  /// The forty-move rule, counted in turns of either side.
  public static let quietTurnsToDraw = 80

  public private(set) var squares: [CheckersPiece?]
  public private(set) var turn: CheckersSide
  /// The piece that captured and can capture again: the turn goes on with it alone.
  public private(set) var chain: Int?
  /// Turns in a row without a capture or a man moving.
  public private(set) var quietTurns: Int
  /// The steps of the turn that ended last, or of the one under way, in order.
  public private(set) var lastTurn: [CheckersStep]
  public private(set) var outcome: CheckersOutcome?

  /// The opening position: twelve men each, dark to move.
  public static let opening = CheckersBoard()

  private init() {
    var squares = [CheckersPiece?](repeating: nil, count: Self.size * Self.size)
    for square in squares.indices where Self.isDark(square) {
      let row = square / Self.size
      if row < 3 { squares[square] = CheckersPiece(side: .light) }
      if row >= Self.size - 3 { squares[square] = CheckersPiece(side: .dark) }
    }
    self.init(squares: squares, turn: .dark)
  }

  /// A position to start from, for tests and puzzles; nothing checks that it could be reached.
  public init(squares: [CheckersPiece?], turn: CheckersSide) {
    self.squares = squares
    self.turn = turn
    chain = nil
    quietTurns = 0
    lastTurn = []
    outcome = nil
  }

  public static func isDark(_ square: Int) -> Bool {
    (square / size + square % size) % 2 == 1
  }

  public func pieces(of side: CheckersSide) -> Int {
    squares.filter { $0?.side == side }.count
  }

  // MARK: Steps

  /// Every step the side to move may make now: only captures while one exists, and only the
  /// chained piece's mid-turn. None once the game is over.
  public func steps() -> [CheckersStep] {
    guard outcome == nil else { return [] }
    if let chain { return jumps(from: chain) }
    let mine = squares.indices.filter { squares[$0]?.side == turn }
    let captures = mine.flatMap(jumps(from:))
    if !captures.isEmpty { return captures }
    return mine.flatMap(slides(from:))
  }

  public func steps(from square: Int) -> [CheckersStep] {
    steps().filter { $0.from == square }
  }

  /// Whether the side to move has to capture this turn.
  public var mustCapture: Bool {
    steps().contains { $0.captured != nil }
  }

  private func directions(of piece: CheckersPiece) -> [(rows: Int, columns: Int)] {
    let ahead = [(piece.side.forward, -1), (piece.side.forward, 1)]
    guard piece.king else { return ahead }
    return ahead + [(-piece.side.forward, -1), (-piece.side.forward, 1)]
  }

  private func square(from square: Int, rows: Int, columns: Int) -> Int? {
    let row = square / Self.size + rows
    let column = square % Self.size + columns
    guard (0..<Self.size).contains(row), (0..<Self.size).contains(column) else { return nil }
    return row * Self.size + column
  }

  private func slides(from start: Int) -> [CheckersStep] {
    guard let piece = squares[start] else { return [] }
    return directions(of: piece).compactMap { direction in
      guard let to = square(from: start, rows: direction.rows, columns: direction.columns),
        squares[to] == nil
      else { return nil }
      return CheckersStep(from: start, to: to)
    }
  }

  private func jumps(from start: Int) -> [CheckersStep] {
    guard let piece = squares[start] else { return [] }
    return directions(of: piece).compactMap { direction in
      guard let over = square(from: start, rows: direction.rows, columns: direction.columns),
        let to = square(from: start, rows: 2 * direction.rows, columns: 2 * direction.columns),
        squares[over]?.side == piece.side.other, squares[to] == nil
      else { return nil }
      return CheckersStep(from: start, to: to)
    }
  }

  // MARK: Playing

  /// Makes one step of the side to move. False, and nothing changes, when it is not one of
  /// `steps()`.
  @discardableResult
  public mutating func play(_ step: CheckersStep) -> Bool {
    guard steps().contains(step), let piece = squares[step.from] else { return false }
    if chain == nil { lastTurn = [] }
    lastTurn.append(step)
    squares[step.from] = nil
    if let captured = step.captured { squares[captured] = nil }
    let crowned = !piece.king && step.to / Self.size == piece.side.crowningRow
    squares[step.to] = CheckersPiece(side: piece.side, king: piece.king || crowned)
    let resets = step.captured != nil || !piece.king
    if step.captured != nil, !crowned, !jumps(from: step.to).isEmpty {
      chain = step.to
      return true
    }
    endTurn(resettingQuiet: resets)
    return true
  }

  private mutating func endTurn(resettingQuiet: Bool) {
    chain = nil
    quietTurns = resettingQuiet ? 0 : quietTurns + 1
    turn = turn.other
    if steps().isEmpty {
      outcome = .won(turn.other)
    } else if quietTurns >= Self.quietTurnsToDraw {
      outcome = .drawn
    }
  }
}
