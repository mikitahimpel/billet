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

extension Store where M == TableMachine {
  /// `arrived` hears each dish for this phone that lands while the table is open.
  @MainActor
  public static func table(
    _ client: KitchenTableClient, arrived: @escaping @MainActor @Sendable (Dish) -> Void
  ) -> TableStore {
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
        await arrived(dish)
        return nil
      }
    }
  }
}
