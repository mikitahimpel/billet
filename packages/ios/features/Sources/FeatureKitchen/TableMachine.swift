import BilletKit
import KitchenInterface
import PuzzlesInterface

/// The pair's kitchen table: every dish either of them served the other, kept as one long round of
/// the `kitchen` game on the pair's move log (docs/kitchen-cooking.md, "Sending a dish"). `place
/// [recipe, stars, burnt, garnish]` serves a dish, `set [n, reaction]` tastes dish `n`. The room
/// knows no recipes; both phones replay the round the same.
public enum TableMachine: Machine {
  public struct Seat: Equatable, Sendable {
    public let me: String
    public let salt: String

    public init(me: String, salt: String) {
      self.me = me
      self.salt = salt
    }
  }

  /// One dish on the table: the move that served it, who served it and what the other said.
  public struct Served: Equatable, Sendable {
    public let n: Int
    public let id: String
    public let by: String
    public let dish: Dish
    public internal(set) var reaction: DishReaction?
  }

  public struct Table: Equatable, Sendable {
    public let seat: Seat
    public internal(set) var sync: PuzzleSync

    /// Every dish, oldest first. A pending one has `n` 0.
    public var dishes: [Served] { TableMachine.replay(sync.log.moves) }

    /// Dishes the partner served this phone that it has not tasted, newest first.
    public var waiting: [Served] {
      dishes.filter { $0.by != seat.me && $0.reaction == nil }.reversed()
    }

    /// The last dishes this phone served, newest first, with what the partner said.
    public var mine: [Served] {
      Array(dishes.filter { $0.by == seat.me }.suffix(TableMachine.shown).reversed())
    }

    /// The last dishes tasted here, newest first.
    public var tasted: [Served] {
      Array(
        dishes.filter { $0.by != seat.me && $0.reaction != nil }.suffix(TableMachine.shown)
          .reversed())
    }
  }

  /// A serve or a taste asked for before the table is open: it waits here and goes once it is.
  public enum Wish: Equatable, Sendable {
    case serve(Dish)
    case taste(n: Int, DishReaction)
  }

  /// The table while it is not open yet: whose it is and what waits to go.
  public struct Away: Equatable, Sendable {
    public let seat: Seat
    public internal(set) var queued: [Wish] = []

    init(seat: Seat) { self.seat = seat }
  }

  public enum State: Equatable, Sendable {
    case closed
    case loading(Away)
    case table(Table)
    /// The room could not be reached; the table opens on the next fetch.
    case offline(Away)
  }

  public enum Event: Equatable, Sendable {
    case opened(Seat)
    case fetched(PuzzleRound?)
    case fetchFailed
    case serve(Dish)
    case taste(n: Int, DishReaction)
    case kept(PuzzleRound)
    case sendFailed
    case relayed(round: String, PuzzleMove)
    case online
    case left
  }

  public enum Output: Equatable, Sendable {
    case fetch
    /// `handsOver` asks the room to tell the partner (the dish push).
    case send(round: String, PuzzleMove, handsOver: Bool)
    /// A dish for this phone landed while the table was open.
    case arrived(Dish)
    /// A dish this phone served is on the table: the room kept it, and the partner is told.
    case delivered(Dish)
    /// A dish this phone served could not go now: the table is away or the send failed. It waits
    /// and goes when the room answers again.
    case stalled
  }

  /// The table's first round; the next is `table-2` once a round is nearly full.
  public static let firstRound = "table-1"
  /// The room keeps 4000 moves a round (`pairGameMovesPerRound`); a round this full moves on.
  static let fullAt = 3990
  /// How many of one's own and tasted dishes the table shows.
  static let shown = 3

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .closed:
      guard case .opened(let seat) = event else { return (state, []) }
      return (.loading(Away(seat: seat)), [.fetch])
    case .loading(let away):
      return whileAway(away, loading: true, event)
    case .offline(let away):
      return whileAway(away, loading: false, event)
    case .table(let table):
      return atTable(table, event)
    }
  }

  private static func whileAway(_ before: Away, loading: Bool, _ event: Event) -> (State, [Output])
  {
    var away = before
    let same: State = loading ? .loading(away) : .offline(away)
    switch event {
    case .fetched(let round):
      return opened(adopt(round, seat: away.seat), with: away.queued)
    case .fetchFailed:
      return (.offline(away), [])
    case .serve(let dish):
      away.queued.append(.serve(dish))
      return (loading ? .loading(away) : .offline(away), [.stalled])
    case .taste(let n, let reaction):
      away.queued.append(.taste(n: n, reaction))
      return (loading ? .loading(away) : .offline(away), [])
    case .online:
      return (same, [.fetch])
    case .left:
      return (.closed, [])
    case .opened, .kept, .sendFailed, .relayed:
      return (same, [])
    }
  }

  /// The table just opened: what waited goes now, in the order it was asked for.
  private static func opened(_ table: Table, with queued: [Wish]) -> (State, [Output]) {
    var state = State.table(table)
    var outputs: [Output] = []
    for wish in queued {
      let event: Event =
        switch wish {
        case .serve(let dish): .serve(dish)
        case .taste(let n, let reaction): .taste(n: n, reaction)
        }
      let (next, more) = transition(state, event)
      state = next
      outputs += more
    }
    return (state, outputs)
  }

  private static func adopt(_ round: PuzzleRound?, seat: Seat) -> Table {
    let log = round.map(PuzzleLog.init) ?? PuzzleLog(game: .kitchen, round: firstRound)
    return Table(seat: seat, sync: PuzzleSync(log: log, me: seat.me, salt: seat.salt))
  }

  private static func atTable(_ before: Table, _ event: Event) -> (State, [Output]) {
    var table = before
    switch event {
    case .serve(let dish):
      var outputs = opening(&table)
      let (_, next) = table.sync.make(.place, dish.args)
      outputs += sends(next, table.sync)
      return (.table(table), outputs)
    case .taste(let n, let reaction):
      guard let served = table.waiting.first(where: { $0.n == n }), served.n > 0 else {
        return (.table(table), [])
      }
      let (_, next) = table.sync.make(.set, [served.n, reaction.rawValue])
      return (.table(table), sends(next, table.sync))
    case .kept(let round), .fetched(.some(let round)):
      let before = Set(table.waiting.map(\.n))
      let mine = keptServes(table)
      let (_, next) = table.sync.kept(round)
      return (
        .table(table),
        sends(next, table.sync) + arrivals(table, after: before) + deliveries(table, after: mine)
      )
    case .sendFailed:
      table.sync.failed()
      let serving = table.sync.log.pending.contains { $0.kind == .place }
      return (.table(table), serving ? [.stalled] : [])
    case .relayed(let round, let move):
      guard round == table.sync.round else { return (.table(table), [.fetch]) }
      let before = Set(table.waiting.map(\.n))
      guard table.sync.received(move) else { return (.table(table), [.fetch]) }
      return (.table(table), arrivals(table, after: before))
    case .online:
      return (.table(table), sends(table.sync.online(), table.sync) + [.fetch])
    case .left:
      return (.closed, [])
    case .opened, .fetched(.none), .fetchFailed:
      return (.table(table), [])
    }
  }

  /// A round to serve into: the table's own once started, a new one when none is or it is full.
  private static func opening(_ table: inout Table) -> [Output] {
    let log = table.sync.log
    let started = log.moves.contains { $0.kind == .start }
    let full = log.kept.count >= fullAt
    guard !started || full else { return [] }
    if full {
      let next = PuzzleLog(game: .kitchen, round: nextRound(after: log.round))
      table.sync = PuzzleSync(log: next, me: table.seat.me, salt: table.seat.salt)
    }
    let (_, next) = table.sync.make(.start)
    return sends(next, table.sync)
  }

  static func nextRound(after round: String) -> String {
    let number = Int(round.split(separator: "-").last ?? "") ?? 1
    return "table-\(number + 1)"
  }

  private static func sends(_ move: PuzzleMove?, _ sync: PuzzleSync) -> [Output] {
    guard let move else { return [] }
    return [.send(round: sync.round, move, handsOver: move.kind == .place)]
  }

  /// The ids of the dishes this phone served that the room has kept.
  private static func keptServes(_ table: Table) -> Set<String> {
    Set(table.sync.log.kept.filter { $0.kind == .place && $0.by == table.seat.me }.map(\.id))
  }

  private static func deliveries(_ table: Table, after before: Set<String>) -> [Output] {
    table.sync.log.kept
      .filter { $0.kind == .place && $0.by == table.seat.me && !before.contains($0.id) }
      .compactMap { Dish(args: $0.args) }
      .map { .delivered($0) }
  }

  private static func arrivals(_ table: Table, after before: Set<Int>) -> [Output] {
    table.waiting.filter { $0.n > 0 && !before.contains($0.n) }.reversed().map { .arrived($0.dish) }
  }

  /// The round's dishes in order, with the reactions their tasting moves gave.
  static func replay(_ moves: [PuzzleMove]) -> [Served] {
    var dishes: [Served] = []
    for move in moves {
      switch move.kind {
      case .place:
        guard let dish = Dish(args: move.args) else { continue }
        dishes.append(Served(n: move.n, id: move.id, by: move.by, dish: dish))
      case .set:
        guard let n = move.arg(0), let raw = move.arg(1),
          let reaction = DishReaction(rawValue: raw),
          let index = dishes.firstIndex(where: { $0.n == n && $0.n > 0 }),
          dishes[index].by != move.by
        else { continue }
        dishes[index].reaction = reaction
      case .start, .clear, .mark, .unmark, .lift:
        continue
      }
    }
    return dishes
  }
}
