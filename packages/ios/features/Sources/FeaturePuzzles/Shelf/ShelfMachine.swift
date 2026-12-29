import BilletKit
import PuzzlesInterface

/// A way up: the cat's shelf, packed by two. Each partner has their own things in hand and only
/// they can put them on the shelf; either may take anything off again, and it goes back to its
/// owner's hand. The shelf is done when everything is on it and the cat can still climb from the
/// door at the bottom to the nook at the top. Nothing is timed, nothing falls, nothing is cleared.
///
/// On one phone (`Seat.together`) both hands are this phone's and it is passed between the two.
public enum ShelfMachine: Machine {
  public struct Seat: Equatable, Sendable {
    public let me: String
    public let salt: String
    /// Both partners on this phone: either hand can be played.
    public let together: Bool

    public init(me: String, salt: String, together: Bool) {
      self.me = me
      self.salt = salt
      self.together = together
    }
  }

  public enum Cat: Equatable, Sendable {
    case watching
    /// The last thing put down left the way up open.
    case pleased
    /// The last thing put down closed the way up.
    case worried
    /// Everything is on the shelf and there is no way up.
    case stuck
    /// Asked for help: pointing at where one of this phone's things goes.
    case pointing(piece: Int)
    /// Asked, with nothing of this phone's left to place.
    case waiting
    case greeting
    case climbing
  }

  public enum Feel: Equatable, Sendable {
    case put, lifted, refused, done
  }

  /// The first move, taught on the shelf until this hand has put something on it: what to touch
  /// next, for the one thing the coaching follows.
  public enum Coach: Equatable, Sendable {
    /// Nothing held: pick this thing from the tray.
    case pick(piece: Int)
    /// Held, but turned unlike its outline: turn it.
    case turn(piece: Int)
    /// Held as its outline shows: tap the outline.
    case place(piece: Int)
  }

  public struct Held: Equatable, Sendable {
    public let id: Int
    public var turns: Int
  }

  public struct Intro: Equatable, Sendable {
    public let seat: Seat
    /// The shelf just finished, shown above the next.
    public var last: ShelfBoard?
    public var offline: Bool
  }

  public struct Play: Equatable, Sendable {
    public let seat: Seat
    public let level: ShelfLevel
    public internal(set) var sync: PuzzleSync
    public internal(set) var board: ShelfBoard
    public internal(set) var held: Held?
    /// Why the last tap put nothing down; nil once one does.
    public internal(set) var refused: ShelfBoard.Problem?
    public internal(set) var partner: PuzzleCursor
    public internal(set) var cat: Cat = .watching

    init(seat: Seat, level: ShelfLevel, sync: PuzzleSync, partner: PuzzleCursor) {
      self.seat = seat
      self.level = level
      self.sync = sync
      self.board = ShelfBoard(level: level, moves: sync.log.moves)
      self.partner = partner
    }

    /// Whose hand this phone plays; nil when both are (`Seat.together`).
    public var hand: ShelfOwner? {
      if seat.together { return nil }
      return sync.log.starter == seat.me ? .first : .second
    }

    public func canPlace(_ piece: ShelfPiece) -> Bool {
      hand.map { piece.owner == $0 } ?? true
    }

    /// This phone's things not yet on the shelf, the held one included.
    public var tray: [ShelfPiece] { board.loose.filter(canPlace) }

    /// The other hand's things not yet on the shelf.
    public var theirs: [ShelfPiece] { board.loose.filter { !canPlace($0) } }

    public var heldPiece: ShelfPiece? { held.flatMap { level.piece($0.id) } }

    /// The piece the partner is holding right now, while both have the shelf open.
    public var partnerHolds: Int? {
      if case .at(let id) = partner, level.piece(id) != nil { id } else { nil }
    }

    public var partnerIsHere: Bool { partner != .away }

    /// The first move's next step, while this hand has never put a thing on this shelf. Nil once
    /// it has, or when the made solution's spot for the thing is taken.
    public var coach: Coach? {
      guard !hasPlacedOwn else { return nil }
      guard let held, let piece = heldPiece else {
        return tray.first(where: hasFreeSpot).map { .pick(piece: $0.id) }
      }
      guard hasFreeSpot(piece), let spot = level.solution[piece.id] else { return nil }
      let matches = piece.shape.turned(held.turns) == piece.shape.turned(spot.turns)
      return matches ? .place(piece: piece.id) : .turn(piece: piece.id)
    }

    /// The outline drawn on the shelf: the cat's when asked, else the coached thing's once held.
    public var outline: Int? {
      if case .pointing(let piece) = cat { return piece }
      switch coach {
      case .turn(let piece), .place(let piece): return piece
      case .pick, nil: return nil
      }
    }

    /// One of this hand's things has been put on this shelf at some point.
    var hasPlacedOwn: Bool {
      sync.log.moves.contains { move in
        guard move.kind == .place, let piece = move.arg(0).flatMap(level.piece) else {
          return false
        }
        return canPlace(piece)
      }
    }

    private func hasFreeSpot(_ piece: ShelfPiece) -> Bool {
      guard let spot = level.solution[piece.id] else { return false }
      return board.problem(piece, spot) == nil
    }
  }

  public enum State: Equatable, Sendable {
    case closed
    case loading(Seat)
    case intro(Intro)
    case playing(Play)
    case done(Play)
  }

  public enum Event: Equatable, Sendable {
    case opened(Seat)
    case fetched(PuzzleRound?)
    case fetchFailed
    case began(seed: UInt64)
    /// A thing from this phone's hand picked up, or put back when it is the one held.
    case picked(Int)
    case turned
    case tapped(ShelfCell)
    case askedCat
    case kept(PuzzleRound)
    case sendFailed
    case relayed(round: String, PuzzleMove)
    case cursor(round: String, PuzzleCursor)
    case partnerLeft
    case online
    case again
    case left
  }

  public enum Output: Equatable, Sendable {
    case fetch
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
    case .intro(let intro):
      return whileIntro(intro, event)
    case .playing(let play):
      return whilePlaying(play, event)
    case .done(let play):
      return whileDone(play, event)
    }
  }

  // MARK: Before the shelf

  private static func whileLoading(_ seat: Seat, _ event: Event) -> (State, [Output]) {
    switch event {
    case .fetched(let round):
      return adopt(round, seat: seat, partner: .away)
    case .fetchFailed:
      return (.intro(Intro(seat: seat, last: nil, offline: true)), [])
    case .left:
      return (.closed, [])
    case .opened, .began, .picked, .turned, .tapped, .askedCat, .kept, .sendFailed, .relayed,
      .cursor, .partnerLeft, .online, .again:
      return (.loading(seat), [])
    }
  }

  private static func whileIntro(_ intro: Intro, _ event: Event) -> (State, [Output]) {
    switch event {
    case .began(let seed):
      let level = ShelfLevel.make(seed: seed)
      let log = PuzzleLog(game: .shelf, round: level.roundID)
      var sync = PuzzleSync(log: log, me: intro.seat.me, salt: intro.seat.salt)
      let (_, next) = sync.make(.start)
      let play = Play(seat: intro.seat, level: level, sync: sync, partner: .away)
      return (.playing(play), sends(next, sync) + [.cursor(round: sync.round, .here)])
    case .fetched(.some(let round)):
      return adopt(round, seat: intro.seat, partner: .away)
    case .relayed(let round, let move):
      return otherRound(round, move, intro.seat)
    case .left:
      return (.closed, [])
    case .opened, .fetched(.none), .fetchFailed, .picked, .turned, .tapped, .askedCat, .kept,
      .sendFailed, .cursor, .partnerLeft, .online, .again:
      return (.intro(intro), [])
    }
  }

  // MARK: Playing

  private static func whilePlaying(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .picked(let id):
      guard let piece = play.level.piece(id), play.tray.contains(piece) else {
        return (.playing(play), [])
      }
      play.refused = nil
      if play.held?.id == id {
        play.held = nil
        return (.playing(play), [.cursor(round: play.sync.round, .here)])
      }
      play.held = Held(id: id, turns: piece.handed)
      return (.playing(play), [.cursor(round: play.sync.round, .at(id))])
    case .turned:
      guard play.held != nil else { return (.playing(play), []) }
      play.held?.turns += 1
      play.refused = nil
      return (.playing(play), [])
    case .tapped(let cell):
      guard play.level.contains(cell) else { return (.playing(play), []) }
      if let held = play.held, let piece = play.heldPiece {
        return put(play, piece, turns: held.turns, at: cell)
      }
      guard let id = play.board.covered[cell] else { return (.playing(play), []) }
      return lift(play, id)
    case .askedCat:
      return asked(play)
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
      return (.playing(play), sends(play.sync.online(), play.sync))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      guard play.sync.received(move) else { return (.playing(play), [.fetch]) }
      return replayed(play, sending: nil)
    case .cursor(let round, let cursor):
      guard round == play.sync.round else { return (.playing(play), []) }
      if !play.partnerIsHere, cursor != .away { play.cat = .greeting }
      play.partner = cursor
      return (.playing(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.playing(play), [])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .began, .again:
      return (.playing(play), [])
    }
  }

  private static func put(
    _ before: Play, _ piece: ShelfPiece, turns: Int, at cell: ShelfCell
  ) -> (State, [Output]) {
    var play = before
    let (placement, problem) = placement(of: piece, turns: turns, at: cell, in: play)
    if let problem {
      play.refused = problem
      return (.playing(play), [.felt(.refused)])
    }
    let args = [piece.id, placement.at.x, placement.at.y, placement.turns]
    let (made, next) = play.sync.make(.place, args)
    play.board.apply(made)
    play.held = nil
    play.refused = nil
    let outputs = sends(next, play.sync) + [.cursor(round: play.sync.round, .here)]
    if play.board.isDone {
      play.cat = .climbing
      return (.done(play), outputs + [.felt(.done)])
    }
    play.cat = mood(after: play.board, before: before.board)
    return (.playing(play), outputs + [.felt(.put)])
  }

  /// Anything on the shelf can come off; a thing of the other hand goes back to theirs.
  private static func lift(_ before: Play, _ id: Int) -> (State, [Output]) {
    var play = before
    let (made, next) = play.sync.make(.lift, [id])
    play.board.apply(made)
    play.refused = nil
    play.cat = .watching
    var outputs = sends(next, play.sync)
    if let piece = play.level.piece(id), play.canPlace(piece) {
      play.held = Held(id: id, turns: before.board.placed[id]?.turns ?? piece.handed)
      outputs.append(.cursor(round: play.sync.round, .at(id)))
    }
    return (.playing(play), outputs + [.felt(.lifted)])
  }

  /// Points at where one of this phone's things goes in the made solution: the held one, else
  /// the first still in hand. The thing is put in the hand turned as the outline shows, so a tap
  /// on the outline lays it there.
  private static func asked(_ before: Play) -> (State, [Output]) {
    var play = before
    guard let piece = play.heldPiece ?? play.tray.first, let spot = play.level.solution[piece.id]
    else {
      play.cat = .waiting
      return (.playing(play), [])
    }
    play.cat = .pointing(piece: piece.id)
    play.held = Held(id: piece.id, turns: spot.turns)
    play.refused = nil
    guard before.held?.id != piece.id else { return (.playing(play), []) }
    return (.playing(play), [.cursor(round: play.sync.round, .at(piece.id))])
  }

  /// Where a tap lays the thing: the outline (the cat's, or the first move's) when the tap is on it
  /// and the thing is turned as it shows, else the first fit under the finger.
  private static func placement(
    of piece: ShelfPiece, turns: Int, at cell: ShelfCell, in play: Play
  ) -> (ShelfPlacement, ShelfBoard.Problem?) {
    let pointed = play.outline == piece.id
    if pointed, let spot = play.level.solution[piece.id],
      piece.shape.turned(turns) == piece.shape.turned(spot.turns),
      play.board.cells(of: piece, spot).contains(cell),
      play.board.problem(piece, spot) == nil
    {
      return (spot, nil)
    }
    return play.board.placement(of: piece, turns: turns, tapped: cell)
  }

  private static func mood(after: ShelfBoard, before: ShelfBoard) -> Cat {
    if after.loose.isEmpty, !after.hasWayUp { return .stuck }
    if before.hasWayUp, !after.hasWayUp { return .worried }
    return .pleased
  }

  /// The shelf after the log changed under it. A held thing the partner's move made impossible to
  /// hold (it is on the shelf now) is let go.
  private static func replayed(_ after: Play, sending next: PuzzleMove?) -> (State, [Output]) {
    var play = after
    play.board = ShelfBoard(level: play.level, moves: play.sync.log.moves)
    if let held = play.held, play.board.placed[held.id] != nil { play.held = nil }
    let outputs = sends(next, play.sync)
    guard play.board.isDone else { return (.playing(play), outputs) }
    play.cat = .climbing
    return (.done(play), outputs + [.felt(.done)])
  }

  // MARK: Done

  private static func whileDone(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return (.done(play), sends(next, play.sync))
    case .sendFailed:
      play.sync.failed()
      return (.done(play), [])
    case .online:
      return (.done(play), sends(play.sync.online(), play.sync))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      return (.done(play), play.sync.received(move) ? [] : [.fetch])
    case .cursor(let round, let cursor):
      if round == play.sync.round { play.partner = cursor }
      return (.done(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.done(play), [])
    case .again:
      let intro = Intro(seat: play.seat, last: play.board, offline: false)
      return (.intro(intro), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .began, .picked, .turned, .tapped, .askedCat:
      return (.done(play), [])
    }
  }

  // MARK: Rounds

  private static func adopt(
    _ round: PuzzleRound?, seat: Seat, partner: PuzzleCursor
  ) -> (State, [Output]) {
    guard let round, let seed = ShelfLevel.parse(roundID: round.id) else {
      return (.intro(Intro(seat: seat, last: nil, offline: false)), [])
    }
    let sync = PuzzleSync(log: PuzzleLog(round), me: seat.me, salt: seat.salt)
    let play = Play(seat: seat, level: ShelfLevel.make(seed: seed), sync: sync, partner: partner)
    let cursor = Output.cursor(round: round.id, .here)
    return (play.board.isDone ? .done(play) : .playing(play), [cursor])
  }

  private static func otherRound(
    _ round: String, _ move: PuzzleMove, _ seat: Seat
  ) -> (State, [Output]) {
    guard move.kind == .start, move.n == 1 else { return (.loading(seat), [.fetch]) }
    return adopt(PuzzleRound(game: .shelf, id: round, moves: [move]), seat: seat, partner: .here)
  }

  private static func sends(_ move: PuzzleMove?, _ sync: PuzzleSync) -> [Output] {
    move.map { [.send(round: sync.round, $0)] } ?? []
  }
}
