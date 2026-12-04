import BilletKit
import PuzzlesInterface

/// Two keys: one lock, two halves of its clues. Either partner turns any dial; each sees only
/// their own clues, ticked while true, and how many of the other's are true. The lock opens when
/// every clue of both is true, so the two have to tell each other what theirs say. Nothing is
/// timed and a wrong code is never scored.
///
/// On one phone (`Seat.together`) both halves are shown and the phone is passed between the two.
public enum KeysMachine: Machine {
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
    case turned, opened
  }

  public struct Intro: Equatable, Sendable {
    public let seat: Seat
    /// The lock just opened, shown above the choice of the next.
    public var last: KeysBoard?
    public var offline: Bool
  }

  public struct Play: Equatable, Sendable {
    public let seat: Seat
    public let lock: KeysLock
    public internal(set) var sync: PuzzleSync
    public internal(set) var board: KeysBoard
    public internal(set) var partner: PuzzleCursor

    init(seat: Seat, lock: KeysLock, sync: PuzzleSync, partner: PuzzleCursor) {
      self.seat = seat
      self.lock = lock
      self.sync = sync
      self.board = KeysBoard(lock: lock, moves: sync.log.moves)
      self.partner = partner
    }

    /// This phone's half; nil when both are on it (`Seat.together`).
    public var half: KeysHalf? {
      if seat.together { return nil }
      return sync.log.starter == seat.me ? .first : .second
    }

    /// The clues this phone shows.
    public var clues: [KeysClue] {
      switch half {
      case .first: lock.first
      case .second: lock.second
      case nil: lock.first + lock.second
      }
    }

    /// The other half, whose clues this phone only counts.
    public var theirs: KeysHalf? {
      switch half {
      case .first: .second
      case .second: .first
      case nil: nil
      }
    }

    public var partnerIsHere: Bool { partner != .away }
  }

  public enum State: Equatable, Sendable {
    case closed
    case loading(Seat)
    case intro(Intro)
    case playing(Play)
    case open(Play)
  }

  public enum Event: Equatable, Sendable {
    case opened(Seat)
    case fetched(PuzzleRound?)
    case fetchFailed
    case began(seed: UInt64, level: KeysLevel)
    /// A dial turned on to its next symbol.
    case turned(Int)
    /// A dial turned back to blank.
    case cleared(Int)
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
    case .open(let play):
      return whileOpen(play, event)
    }
  }

  // MARK: Before the lock

  private static func whileLoading(_ seat: Seat, _ event: Event) -> (State, [Output]) {
    switch event {
    case .fetched(let round):
      return adopt(round, seat: seat, partner: .away)
    case .fetchFailed:
      return (.intro(Intro(seat: seat, last: nil, offline: true)), [])
    case .left:
      return (.closed, [])
    case .opened, .began, .turned, .cleared, .kept, .sendFailed, .relayed, .cursor, .partnerLeft,
      .online, .again:
      return (.loading(seat), [])
    }
  }

  private static func whileIntro(_ intro: Intro, _ event: Event) -> (State, [Output]) {
    switch event {
    case .began(let seed, let level):
      let lock = KeysLock.make(seed: seed, level: level)
      let log = PuzzleLog(game: .keys, round: lock.roundID)
      var sync = PuzzleSync(log: log, me: intro.seat.me, salt: intro.seat.salt)
      let (_, next) = sync.make(.start)
      let play = Play(seat: intro.seat, lock: lock, sync: sync, partner: .away)
      return (.playing(play), sends(next, sync) + [.cursor(round: sync.round, .here)])
    case .fetched(.some(let round)):
      return adopt(round, seat: intro.seat, partner: .away)
    case .relayed(let round, let move):
      return otherRound(round, move, intro.seat)
    case .left:
      return (.closed, [])
    case .opened, .fetched(.none), .fetchFailed, .turned, .cleared, .kept, .sendFailed, .cursor,
      .partnerLeft, .online, .again:
      return (.intro(intro), [])
    }
  }

  // MARK: Playing

  private static func whilePlaying(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .turned(let dial):
      guard play.board.dials.indices.contains(dial) else { return (.playing(play), []) }
      return moved(play, .set, [dial, play.board.next(after: dial)])
    case .cleared(let dial):
      guard play.board.dials.indices.contains(dial), play.board.dials[dial] != nil else {
        return (.playing(play), [])
      }
      return moved(play, .clear, [dial])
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
      if round == play.sync.round { play.partner = cursor }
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

  private static func moved(
    _ before: Play, _ kind: PuzzleMove.Kind, _ args: [Int]
  ) -> (State, [Output]) {
    var play = before
    let (made, next) = play.sync.make(kind, args)
    play.board.apply(made)
    let outputs = sends(next, play.sync)
    guard play.board.isOpen else { return (.playing(play), outputs + [.felt(.turned)]) }
    return (.open(play), outputs + [.felt(.opened)])
  }

  /// The dials after the log changed under them; the partner's last turn may open the lock.
  private static func replayed(_ after: Play, sending next: PuzzleMove?) -> (State, [Output]) {
    var play = after
    play.board = KeysBoard(lock: play.lock, moves: play.sync.log.moves)
    let outputs = sends(next, play.sync)
    guard play.board.isOpen else { return (.playing(play), outputs) }
    return (.open(play), outputs + [.felt(.opened)])
  }

  // MARK: Open

  private static func whileOpen(_ before: Play, _ event: Event) -> (State, [Output]) {
    var play = before
    switch event {
    case .kept(let round), .fetched(.some(let round)):
      let (adoption, next) = play.sync.kept(round)
      guard adoption == .updated else {
        return adopt(round, seat: play.seat, partner: play.partner)
      }
      return (.open(play), sends(next, play.sync))
    case .sendFailed:
      play.sync.failed()
      return (.open(play), [])
    case .online:
      return (.open(play), sends(play.sync.online(), play.sync))
    case .relayed(let round, let move):
      guard round == play.sync.round else { return otherRound(round, move, play.seat) }
      return (.open(play), play.sync.received(move) ? [] : [.fetch])
    case .cursor(let round, let cursor):
      if round == play.sync.round { play.partner = cursor }
      return (.open(play), [])
    case .partnerLeft:
      play.partner = .away
      return (.open(play), [])
    case .again:
      let intro = Intro(seat: play.seat, last: play.board, offline: false)
      return (.intro(intro), [.cursor(round: play.sync.round, .away)])
    case .left:
      return (.closed, [.cursor(round: play.sync.round, .away)])
    case .opened, .fetched(.none), .fetchFailed, .began, .turned, .cleared:
      return (.open(play), [])
    }
  }

  // MARK: Rounds

  private static func adopt(
    _ round: PuzzleRound?, seat: Seat, partner: PuzzleCursor
  ) -> (State, [Output]) {
    guard let round, let made = KeysLock.parse(roundID: round.id) else {
      return (.intro(Intro(seat: seat, last: nil, offline: false)), [])
    }
    let lock = KeysLock.make(seed: made.seed, level: made.level)
    let sync = PuzzleSync(log: PuzzleLog(round), me: seat.me, salt: seat.salt)
    let play = Play(seat: seat, lock: lock, sync: sync, partner: partner)
    let cursor = Output.cursor(round: round.id, .here)
    return (play.board.isOpen ? .open(play) : .playing(play), [cursor])
  }

  private static func otherRound(
    _ round: String, _ move: PuzzleMove, _ seat: Seat
  ) -> (State, [Output]) {
    guard move.kind == .start, move.n == 1 else { return (.loading(seat), [.fetch]) }
    return adopt(PuzzleRound(game: .keys, id: round, moves: [move]), seat: seat, partner: .here)
  }

  private static func sends(_ move: PuzzleMove?, _ sync: PuzzleSync) -> [Output] {
    move.map { [.send(round: sync.round, $0)] } ?? []
  }
}
