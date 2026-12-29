import BilletKit
import PuzzlesInterface

/// Sudoku for two: one board in the pair's room. Either partner can play it alone at any hour; when
/// both have it open, each sees where the other's finger is. Digits are each partner's own colour,
/// a clash is shown softly and never refused, and the cat finds wrong digits only when asked.
public enum SudokuMachine: Machine {
  /// Who plays on this phone, and the salt for this sitting's move ids (`PuzzleSync`).
  public struct Seat: Equatable, Sendable {
    public let me: String
    public let salt: String

    public init(me: String, salt: String) {
      self.me = me
      self.salt = salt
    }
  }

  /// What the cat makes of the last thing that happened.
  public enum Cat: Equatable, Sendable {
    case watching
    /// A row, column or box was finished.
    case purring
    /// The last digit clashes with another in its row, column or box.
    case puzzled
    /// Asked to check: this many digits are not right yet.
    case sniffed(wrong: Int)
    /// The partner opened the board.
    case greeting
    case proud
  }

  public enum Feel: Equatable, Sendable {
    case tap, finished, solved
  }

  public struct Choosing: Equatable, Sendable {
    public let seat: Seat
    /// The board just solved, shown above the choice.
    public var last: SudokuBoard?
    /// The room did not answer, so a puzzle started now stays on this phone until it does.
    public var offline: Bool
  }

  /// A round known by its id, its puzzle being made off the main thread.
  public struct Making: Equatable, Sendable {
    public var sync: PuzzleSync
    public let seed: UInt64
    public let level: SudokuLevel
    public var partner: PuzzleCursor
  }

  public struct Play: Equatable, Sendable {
    public let puzzle: SudokuPuzzle
    public internal(set) var sync: PuzzleSync
    public internal(set) var board: SudokuBoard
    public internal(set) var selected: Int?
    public internal(set) var pencil = false
    public internal(set) var partner: PuzzleCursor
    /// Cells the cat pointed at when asked; each is let go once it changes.
    public internal(set) var sniffed: Set<Int> = []
    public internal(set) var cat: Cat = .watching

    init(puzzle: SudokuPuzzle, sync: PuzzleSync, partner: PuzzleCursor) {
      self.puzzle = puzzle
      self.sync = sync
      self.board = SudokuBoard(puzzle: puzzle, moves: sync.log.moves)
      self.partner = partner
    }

    var seat: Seat { Seat(me: sync.me, salt: sync.salt) }

    public func isMine(_ entry: SudokuBoard.Entry) -> Bool { entry.by == sync.me }

    /// The partner's cell, while they have this board open with a cell picked.
    public var partnerCell: Int? {
      if case .at(let cell) = partner, (0..<SudokuGrid.count).contains(cell) { cell } else { nil }
    }

    public var partnerIsHere: Bool { partner != .away }

    /// The first move's next step, while this phone has never set a digit on this board: a cell
    /// where only one digit can go, then that digit. Nil once a digit is set, or when no empty cell
    /// has a single candidate.
    public var coach: Coach? {
      let setOne = sync.log.moves.contains { $0.kind == .set && $0.by == sync.me }
      guard !setOne, let cell = firstSingle else { return nil }
      return selected == cell ? .digit(puzzle.solution[cell]) : .cell(cell)
    }

    /// The first empty cell, in reading order, where one digit alone can go and it is the right
    /// one: a digit set wrong elsewhere can leave a single candidate that isn't.
    private var firstSingle: Int? {
      let grid = board.grid
      return (0..<SudokuGrid.count).first { cell in
        grid[cell] == 0 && grid.candidates(cell) == 1 << puzzle.solution[cell]
      }
    }
  }

  /// The first move, taught on the board: which cell to tap, then which digit.
  public enum Coach: Equatable, Sendable {
    case cell(Int)
    case digit(Int)
  }

  public enum State: Equatable, Sendable {
    case closed
    case loading(Seat)
    case choosing(Choosing)
    case making(Making)
    case playing(Play)
    case solved(Play)
  }

  public enum Event: Equatable, Sendable {
    case opened(Seat)
    /// The room's round of this game, or nil when it has none.
    case fetched(PuzzleRound?)
    case fetchFailed
    case chose(SudokuLevel, seed: UInt64)
    case made(SudokuPuzzle)
    case tapped(Int)
    case digit(Int)
    case erased
    case pencilToggled
    case askedCat
    /// The room's round after a move this phone sent.
    case kept(PuzzleRound)
    case sendFailed
    /// A move the room kept, relayed live; this phone's own come back too.
    case relayed(round: String, PuzzleMove)
    case cursor(round: String, PuzzleCursor)
    case partnerLeft
    /// The room's socket opened again: what waited can go now.
    case online
    case newPuzzle
    case left
  }

  public enum Output: Equatable, Sendable {
    case fetch
    case make(seed: UInt64, level: SudokuLevel)
    case send(round: String, PuzzleMove)
    case cursor(round: String, PuzzleCursor)
    case felt(Feel)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .closed:
      guard case .opened(let seat) = event else { return (state, []) }
      return (.loading(seat), [.fetch])
    case .loading(let seat):
      return whileLoading(seat, event)
    case .choosing(let choosing):
      return whileChoosing(choosing, event)
    case .making(let making):
      return whileMaking(making, event)
    case .playing(let play):
      return whilePlaying(play, event)
    case .solved(let play):
      return whileSolved(play, event)
    }
  }

  // MARK: Before the board

  private static func whileLoading(_ seat: Seat, _ event: Event) -> (State, [Output]) {
    switch event {
    case .fetched(let round):
      return adopt(round, seat: seat, partner: .away)
    case .fetchFailed:
      return (.choosing(Choosing(seat: seat, last: nil, offline: true)), [])
    case .left:
      return (.closed, [])
    case .opened, .chose, .made, .tapped, .digit, .erased, .pencilToggled, .askedCat, .kept,
      .sendFailed, .relayed, .cursor, .partnerLeft, .online, .newPuzzle:
      return (.loading(seat), [])
    }
  }

  private static func whileChoosing(_ choosing: Choosing, _ event: Event) -> (State, [Output]) {
    switch event {
    case .chose(let level, let seed):
      return start(level: level, seed: seed, seat: choosing.seat)
    case .fetched(.some(let round)):
      // A round the partner started while this phone was choosing.
      return adopt(round, seat: choosing.seat, partner: .away)
    case .relayed(let round, let move):
      return otherRound(round, move, choosing.seat)
    case .left:
      return (.closed, [])
    case .opened, .fetched(.none), .fetchFailed, .made, .tapped, .digit, .erased, .pencilToggled,
      .askedCat, .kept, .sendFailed, .cursor, .partnerLeft, .online, .newPuzzle:
      return (.choosing(choosing), [])
    }
  }

  private static func whileMaking(_ before: Making, _ event: Event) -> (State, [Output]) {
    var making = before
    switch event {
    case .made(let puzzle):
      guard puzzle.roundID == making.sync.round else { return (.making(making), []) }
      let play = Play(puzzle: puzzle, sync: making.sync, partner: making.partner)
      let cursor = Output.cursor(round: puzzle.roundID, .here)
      return (play.board.isSolved ? .solved(play) : .playing(play), [cursor])
    case .kept(let round), .fetched(.some(let round)):
      let seat = Seat(me: making.sync.me, salt: making.sync.salt)
      let (adoption, next) = making.sync.kept(round)
      guard adoption == .updated else { return adopt(round, seat: seat, partner: making.partner) }
      return (.making(making), sends(next, making.sync))
    case .sendFailed:
      making.sync.failed()
      return (.making(making), [])
    case .relayed(let round, let move):
      let seat = Seat(me: making.sync.me, salt: making.sync.salt)
      guard round == making.sync.round else { return otherRound(round, move, seat) }
      return (.making(making), making.sync.received(move) ? [] : [.fetch])
    case .cursor(let round, let cursor):
      if round == making.sync.round { making.partner = cursor }
      return (.making(making), [])
    case .partnerLeft:
      making.partner = .away
      return (.making(making), [])
    case .online:
      return (.making(making), sends(making.sync.online(), making.sync))
    case .left:
      return (.closed, [.cursor(round: making.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .chose, .tapped, .digit, .erased, .pencilToggled,
      .askedCat, .newPuzzle:
      return (.making(making), [])
    }
  }

  // MARK: Playing

  private static func whilePlaying(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .tapped(let cell):
      guard (0..<SudokuGrid.count).contains(cell) else { return (.playing(play), []) }
      play.selected = cell
      return (.playing(play), [.cursor(round: play.sync.round, .at(cell))])
    case .digit(let digit):
      guard (1...9).contains(digit), let cell = play.selected, !play.puzzle.isGiven(cell) else {
        return (.playing(play), [])
      }
      return written(play, cell: cell, move: write(digit, at: cell, in: play))
    case .erased:
      guard let cell = play.selected, !play.puzzle.isGiven(cell),
        play.board.entries[cell] != nil || play.board.marks[cell] != nil
      else { return (.playing(play), []) }
      return written(play, cell: cell, move: (.clear, [cell]))
    case .pencilToggled:
      play.pencil.toggle()
      return (.playing(play), [])
    case .askedCat:
      play.sniffed = play.board.wrong
      play.cat = .sniffed(wrong: play.sniffed.count)
      return (.playing(play), [])
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return replayed(play, from: before, sending: next)
    case .sendFailed:
      play.sync.failed()
      return (.playing(play), [])
    case .online:
      return (.playing(play), sends(play.sync.online(), play.sync))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      guard play.sync.received(move) else { return (.playing(play), [.fetch]) }
      return replayed(play, from: before, sending: nil)
    case .cursor(let round, let cursor):
      guard round == play.sync.round else { return (.playing(play), []) }
      if !play.partnerIsHere, cursor != .away { play.cat = .greeting }
      play.partner = cursor
      return (.playing(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.playing(play), [])
    case .newPuzzle:
      let choosing = Choosing(seat: play.seat, last: nil, offline: false)
      return (.choosing(choosing), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .chose, .made:
      return (.playing(play), [])
    }
  }

  /// A digit, the same digit again to take it out, or a pencil mark on or off.
  private static func write(
    _ digit: Int, at cell: Int, in play: Play
  ) -> (PuzzleMove.Kind, [Int]) {
    if play.pencil, play.board.entries[cell] == nil {
      let held = play.board.marks[cell]?.contains(digit) == true
      return (held ? .unmark : .mark, [cell, digit])
    }
    if play.board.entries[cell]?.digit == digit { return (.clear, [cell]) }
    return (.set, [cell, digit])
  }

  private static func written(
    _ before: Play, cell: Int, move: (kind: PuzzleMove.Kind, args: [Int])
  ) -> (State, [Output]) {
    var play = before
    let (made, next) = play.sync.make(move.kind, move.args)
    play.board.apply(made)
    play.sniffed.remove(cell)
    var outputs = sends(next, play.sync)
    if play.board.isSolved {
      play.cat = .proud
      return (.solved(play), outputs + [.felt(.solved)])
    }
    if play.board.finishedUnits.count > before.board.finishedUnits.count {
      play.cat = .purring
      return (.playing(play), outputs + [.felt(.finished)])
    }
    play.cat = play.board.clashes.contains(cell) ? .puzzled : .watching
    outputs.append(.felt(.tap))
    return (.playing(play), outputs)
  }

  /// The board after the log changed under it: the partner's move, or the room's view.
  private static func replayed(
    _ after: Play, from before: Play, sending next: PuzzleMove?
  ) -> (State, [Output]) {
    var play = after
    play.board = SudokuBoard(puzzle: play.puzzle, moves: play.sync.log.moves)
    play.sniffed = play.sniffed.filter { play.board.entries[$0] == before.board.entries[$0] }
    let outputs = sends(next, play.sync)
    guard play.board.isSolved else { return (.playing(play), outputs) }
    play.cat = .proud
    return (.solved(play), outputs + [.felt(.solved)])
  }

  // MARK: Solved

  private static func whileSolved(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return (.solved(play), sends(next, play.sync))
    case .sendFailed:
      play.sync.failed()
      return (.solved(play), [])
    case .online:
      return (.solved(play), sends(play.sync.online(), play.sync))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      return (.solved(play), play.sync.received(move) ? [] : [.fetch])
    case .cursor(let round, let cursor):
      if round == play.sync.round { play.partner = cursor }
      return (.solved(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.solved(play), [])
    case .newPuzzle:
      let choosing = Choosing(seat: play.seat, last: play.board, offline: false)
      return (.choosing(choosing), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .chose, .made, .tapped, .digit, .erased,
      .pencilToggled, .askedCat:
      return (.solved(play), [])
    }
  }

  // MARK: Rounds

  /// A new round of this phone's choosing: made here, its start sent to the room.
  private static func start(level: SudokuLevel, seed: UInt64, seat: Seat) -> (State, [Output]) {
    let round = SudokuPuzzle.roundID(seed: seed, level: level)
    var sync = PuzzleSync(log: PuzzleLog(game: .sudoku, round: round), me: seat.me, salt: seat.salt)
    let (_, next) = sync.make(.start)
    let making = Making(sync: sync, seed: seed, level: level, partner: .away)
    return (.making(making), [.make(seed: seed, level: level)] + sends(next, sync))
  }

  /// The room's round, to be made on this phone; a choice when the room has none this build reads.
  private static func adopt(
    _ round: PuzzleRound?, seat: Seat, partner: PuzzleCursor
  ) -> (State, [Output]) {
    guard let round, let (seed, level) = SudokuPuzzle.parse(roundID: round.id) else {
      return (.choosing(Choosing(seat: seat, last: nil, offline: false)), [])
    }
    let sync = PuzzleSync(log: PuzzleLog(round), me: seat.me, salt: seat.salt)
    let making = Making(sync: sync, seed: seed, level: level, partner: partner)
    return (.making(making), [.make(seed: seed, level: level)])
  }

  /// A move of a round this phone does not hold: a start is the partner opening a new puzzle;
  /// anything else means this phone is behind, and fetches.
  private static func otherRound(
    _ round: String, _ move: PuzzleMove, _ seat: Seat
  ) -> (State, [Output]) {
    guard move.kind == .start, move.n == 1 else { return (.loading(seat), [.fetch]) }
    return adopt(PuzzleRound(game: .sudoku, id: round, moves: [move]), seat: seat, partner: .here)
  }

  private static func sends(_ move: PuzzleMove?, _ sync: PuzzleSync) -> [Output] {
    move.map { [.send(round: sync.round, $0)] } ?? []
  }
}
