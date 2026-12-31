import BilletKit
import PuzzlesInterface

/// Checkers for two, by turns, each on their own phone: one game in the pair's room, a step at a
/// time. The partner hears it is their move when a turn ends; nothing is timed and no tally is
/// kept between games.
///
/// On one phone (`Seat.together`) both sides are played from it, passed between two people.
public enum CheckersMachine: Machine {
  public struct Seat: Equatable, Sendable {
    public let me: String
    public let salt: String
    public let together: Bool

    public init(me: String, salt: String, together: Bool) {
      self.me = me
      self.salt = salt
      self.together = together
    }
  }

  public enum Feel: Equatable, Sendable {
    /// A piece picked up or put back.
    case picked
    /// A step made.
    case moved
    /// A piece that cannot move now, or a tap while it is the partner's move.
    case refused
    /// The partner's turn ended while this phone watched: it is this phone's move.
    case yourTurn
    /// The game ended with this phone's side winning, or both sides on it.
    case won
    /// The game ended another way: the partner won, or a draw.
    case ended
  }

  public struct Intro: Equatable, Sendable {
    public let seat: Seat
    /// The game that ended, shown above the start of the next.
    public var last: CheckersGame?
    public var offline: Bool

    /// Whether this phone moves first in the next game: the one who moved second last time does.
    public var startsNext: Bool {
      guard let last, !seat.together else { return true }
      return last.side(of: seat.me) == .light
    }
  }

  public struct Play: Equatable, Sendable {
    public let seat: Seat
    public internal(set) var sync: PuzzleSync
    public internal(set) var game: CheckersGame
    /// The piece this phone has picked up.
    public internal(set) var selected: Int?
    public internal(set) var partner: PuzzleCursor

    init(seat: Seat, sync: PuzzleSync, partner: PuzzleCursor) {
      self.seat = seat
      self.sync = sync
      self.game = CheckersGame(
        round: sync.round, moves: sync.log.moves, checksMover: !seat.together)
      self.partner = partner
      selected = nil
      // Mid-capture on this phone's turn, the chained piece stays in hand.
      if isMyTurn { selected = game.board.chain }
    }

    public var board: CheckersBoard { game.board }

    /// The side drawn at the bottom of this phone's board: its own, or dark when both are here.
    public var mine: CheckersSide {
      if seat.together { return .dark }
      return game.side(of: seat.me) ?? .dark
    }

    public var isMyTurn: Bool {
      board.outcome == nil && game.plays(seat.me, board.turn)
    }

    /// Where the picked piece may go.
    public var targets: [Int] {
      guard let selected else { return [] }
      return board.steps(from: selected).map(\.to)
    }

    /// The partner's picked piece, while they have the game open.
    public var partnerSquare: Int? {
      guard case .at(let square) = partner, board.squares.indices.contains(square) else {
        return nil
      }
      return square
    }

    public var partnerIsHere: Bool { partner != .away }

    /// The first move's next step, on this phone's turn while it has never moved in this game: a
    /// piece that can move, then a square it can go to. Nil once it has moved.
    public var coach: Coach? {
      let movedOnce = sync.log.moves.contains { $0.kind == .place && $0.by == seat.me }
      guard isMyTurn, !movedOnce, board.chain == nil else { return nil }
      if let target = targets.first { return .target(target) }
      return board.steps().first.map { .piece($0.from) }
    }
  }

  /// The first move, taught on the board: which piece to pick up, then where it goes.
  public enum Coach: Equatable, Sendable {
    case piece(Int)
    case target(Int)
  }

  public enum State: Equatable, Sendable {
    case closed
    case loading(Seat)
    case intro(Intro)
    case playing(Play)
    case over(Play)
  }

  public enum Event: Equatable, Sendable {
    case opened(Seat)
    case fetched(PuzzleRound?)
    case fetchFailed
    case began(seed: UInt64)
    case tapped(Int)
    case kept(PuzzleRound)
    case sendFailed
    case relayed(round: String, PuzzleMove)
    case cursor(round: String, PuzzleCursor)
    case partnerLeft
    case online
    /// Leave this game for the start of a new one; mid-game the view asks first.
    case again
    case left
  }

  public enum Output: Equatable, Sendable {
    case fetch
    /// `handsOver`: the move ends this phone's turn, so the room tells the partner.
    case send(round: String, PuzzleMove, handsOver: Bool)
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
    case .intro(let intro):
      return whileIntro(intro, event)
    case .playing(let play):
      return whilePlaying(play, event)
    case .over(let play):
      return whileOver(play, event)
    }
  }

  // MARK: Before a game

  private static func whileLoading(_ seat: Seat, _ event: Event) -> (State, [Output]) {
    switch event {
    case .fetched(let round):
      return adopt(round, seat: seat, partner: .away)
    case .fetchFailed:
      return (.intro(Intro(seat: seat, last: nil, offline: true)), [])
    case .left:
      return (.closed, [])
    case .opened, .began, .tapped, .kept, .sendFailed, .relayed, .cursor, .partnerLeft, .online,
      .again:
      return (.loading(seat), [])
    }
  }

  private static func whileIntro(_ intro: Intro, _ event: Event) -> (State, [Output]) {
    switch event {
    case .began(let seed):
      let round = CheckersGame.roundID(seed: seed)
      let first: CheckersGame.First = intro.startsNext ? .starter : .partner
      var sync = PuzzleSync(
        log: PuzzleLog(game: .checkers, round: round), me: intro.seat.me, salt: intro.seat.salt)
      let (_, next) = sync.make(.start, [first.rawValue])
      let play = Play(seat: intro.seat, sync: sync, partner: .away)
      return (.playing(play), sends(next, play) + [.cursor(round: round, .here)])
    case .fetched(.some(let round)):
      return adopt(round, seat: intro.seat, partner: .away)
    case .relayed(let round, let move):
      return otherRound(round, move, intro.seat)
    case .left:
      return (.closed, [])
    case .opened, .fetched(.none), .fetchFailed, .tapped, .kept, .sendFailed, .cursor,
      .partnerLeft, .online, .again:
      return (.intro(intro), [])
    }
  }

  // MARK: Playing

  private static func whilePlaying(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .tapped(let square):
      return tapped(play, square)
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return replayed(play, sending: next)
    case .sendFailed:
      play.sync.failed()
      return (.playing(play), [])
    case .online:
      return (.playing(play), sends(play.sync.online(), play))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      guard play.sync.received(move) else { return (.playing(play), [.fetch]) }
      return replayed(play, sending: nil)
    case .cursor(let round, let cursor):
      if round == play.sync.round { play.partner = cursor }
      return (.playing(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.playing(play), [])
    case .again:
      let intro = Intro(seat: play.seat, last: nil, offline: false)
      return (.intro(intro), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .began:
      return (.playing(play), [])
    }
  }

  /// Picks up a piece, puts it down, or steps the picked one to a square it may reach.
  private static func tapped(_ before: Play, _ square: Int) -> (State, [Output]) {
    var play = before
    guard play.isMyTurn, play.board.squares.indices.contains(square) else {
      return (.playing(play), [.felt(.refused)])
    }
    if let from = play.selected, play.targets.contains(square) {
      return stepped(play, CheckersStep(from: from, to: square))
    }
    if play.board.chain != nil {
      return (.playing(play), [.felt(.refused)])
    }
    if square == play.selected {
      play.selected = nil
      return (.playing(play), [.felt(.picked), .cursor(round: play.sync.round, .here)])
    }
    guard play.board.squares[square]?.side == play.board.turn else {
      let wasHolding = play.selected != nil
      play.selected = nil
      let cursor = Output.cursor(round: play.sync.round, .here)
      return (.playing(play), wasHolding ? [cursor] : [])
    }
    guard !play.board.steps(from: square).isEmpty else {
      return (.playing(play), [.felt(.refused)])
    }
    play.selected = square
    return (.playing(play), [.felt(.picked), .cursor(round: play.sync.round, .at(square))])
  }

  private static func stepped(_ before: Play, _ step: CheckersStep) -> (State, [Output]) {
    var play = before
    let (made, next) = play.sync.make(.place, [step.from, step.to])
    let passed = play.game.apply(made)
    play.selected = play.board.chain
    let cursor = Output.cursor(round: play.sync.round, play.selected.map(PuzzleCursor.at) ?? .here)
    let sending =
      next == made
      ? [Output.send(round: play.sync.round, made, handsOver: passed)] : sends(next, play)
    let outputs = sending + [cursor]
    guard play.board.outcome != nil else { return (.playing(play), outputs + [.felt(.moved)]) }
    return (.over(play), outputs + [.felt(ending(play))])
  }

  /// The game after the log changed under it; the partner's last step may end it.
  private static func replayed(_ after: Play, sending next: PuzzleMove?) -> (State, [Output]) {
    var play = after
    play.game = CheckersGame(
      round: play.sync.round, moves: play.sync.log.moves, checksMover: !play.seat.together)
    play.selected = kept(play.selected, in: play)
    let outputs = sends(next, play)
    guard play.board.outcome != nil else {
      let handedHere = !after.isMyTurn && play.isMyTurn
      return (.playing(play), outputs + (handedHere ? [.felt(.yourTurn)] : []))
    }
    return (.over(play), outputs + [.felt(ending(play))])
  }

  /// The picked piece while it can still move this turn; the chained piece always.
  private static func kept(_ selected: Int?, in play: Play) -> Int? {
    if let chain = play.board.chain, play.isMyTurn { return chain }
    guard let selected, play.isMyTurn, !play.board.steps(from: selected).isEmpty else {
      return nil
    }
    return selected
  }

  private static func ending(_ play: Play) -> Feel {
    switch play.board.outcome {
    case .won(let side) where play.seat.together || side == play.mine: .won
    case .won, .drawn, nil: .ended
    }
  }

  // MARK: Over

  private static func whileOver(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return (.over(play), sends(next, play))
    case .sendFailed:
      play.sync.failed()
      return (.over(play), [])
    case .online:
      return (.over(play), sends(play.sync.online(), play))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      return (.over(play), play.sync.received(move) ? [] : [.fetch])
    case .cursor(let round, let cursor):
      if round == play.sync.round { play.partner = cursor }
      return (.over(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.over(play), [])
    case .again:
      let intro = Intro(seat: play.seat, last: play.game, offline: false)
      return (.intro(intro), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .began, .tapped:
      return (.over(play), [])
    }
  }

  // MARK: Rounds

  private static func adopt(
    _ round: PuzzleRound?, seat: Seat, partner: PuzzleCursor
  ) -> (State, [Output]) {
    guard let round, CheckersGame.isRoundID(round.id) else {
      return (.intro(Intro(seat: seat, last: nil, offline: false)), [])
    }
    let sync = PuzzleSync(log: PuzzleLog(round), me: seat.me, salt: seat.salt)
    let play = Play(seat: seat, sync: sync, partner: partner)
    let cursor = Output.cursor(round: round.id, .here)
    return (play.board.outcome == nil ? .playing(play) : .over(play), [cursor])
  }

  private static func otherRound(
    _ round: String, _ move: PuzzleMove, _ seat: Seat
  ) -> (State, [Output]) {
    guard move.kind == .start, move.n == 1 else { return (.loading(seat), [.fetch]) }
    let started = PuzzleRound(game: .checkers, id: round, moves: [move])
    return adopt(started, seat: seat, partner: .here)
  }

  private static func sends(_ move: PuzzleMove?, _ play: Play) -> [Output] {
    guard let move else { return [] }
    let handsOver = CheckersGame.handsOver(
      move, in: play.sync.log.moves, round: play.sync.round, checksMover: !play.seat.together)
    return [.send(round: play.sync.round, move, handsOver: handsOver)]
  }
}
