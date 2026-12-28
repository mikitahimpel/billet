import BilletKit
import KitchenInterface
import PuzzlesInterface

public typealias TableStore = Store<TableMachine>

/// The table's way to the pair's move log; the app builds it from the puzzles' client.
public struct KitchenTableClient: Sendable {
  /// The table's round, nil when none was started; a failure when the room cannot be reached.
  public var fetch: @Sendable () async -> Result<PuzzleRound?, TableUnreachable>
  /// The room's round after the move, nil when it was not stored. `handsOver` asks for the push.
  public var send: @Sendable (_ round: String, PuzzleMove, _ handsOver: Bool) async -> PuzzleRound?

  public init(
    fetch: @escaping @Sendable () async -> Result<PuzzleRound?, TableUnreachable>,
    send: @escaping @Sendable (String, PuzzleMove, Bool) async -> PuzzleRound?
  ) {
    self.fetch = fetch
    self.send = send
  }
}

public struct TableUnreachable: Error, Equatable, Sendable {
  public init() {}
}

/// What the table tells the app as it goes: a dish for this phone landed, one served from here
/// reached the room, or one could not go yet.
public struct TableNews: Sendable {
  public var arrived: @MainActor @Sendable (Dish) -> Void
  public var delivered: @MainActor @Sendable (Dish) -> Void
  public var stalled: @MainActor @Sendable () -> Void

  public init(
    arrived: @escaping @MainActor @Sendable (Dish) -> Void,
    delivered: @escaping @MainActor @Sendable (Dish) -> Void,
    stalled: @escaping @MainActor @Sendable () -> Void
  ) {
    self.arrived = arrived
    self.delivered = delivered
    self.stalled = stalled
  }
}

extension Store where M == TableMachine {
  @MainActor
  public static func table(_ client: KitchenTableClient, news: TableNews) -> TableStore {
    TableStore(initial: .closed) { output in
      switch output {
      case .fetch:
        switch await client.fetch() {
        case .success(let round): return .fetched(round)
        case .failure: return .fetchFailed
        }
      case .send(let round, let move, let handsOver):
        guard let kept = await client.send(round, move, handsOver) else { return .sendFailed }
        return .kept(kept)
      case .arrived(let dish):
        await news.arrived(dish)
        return nil
      case .delivered(let dish):
        await news.delivered(dish)
        return nil
      case .stalled:
        await news.stalled()
        return nil
      }
    }
  }
}
