import FeatureKitchen
import FeaturePuzzles
import Foundation
import KitchenInterface
import Observation
import PuzzlesInterface

/// The pair's kitchen table on this phone (docs/kitchen-cooking.md): dishes the partner served, waiting to be
/// tasted, and the last ones this phone served. Opened while the kitchen is on; the room's kitchen events end here.
@MainActor
@Observable
final class KitchenModel {
    private(set) var table: TableStore?
    /// The last dish that landed while the table was open, for Home to mention.
    private(set) var arrived: Dish?

    /// Opens the table on `client`, or fetches it again when it is open.
    func connect(_ client: PuzzleClient, me: String) {
        if let table {
            table.send(.online)
            return
        }
        let store = TableStore.table(Self.tableClient(client)) { [weak self] dish in self?.arrived = dish }
        table = store
        store.send(.opened(TableMachine.Seat(me: me, salt: Self.salt())))
    }

    func disconnect() {
        table?.send(.left)
        table = nil
    }

    func refresh() { table?.send(.online) }

    func serve(_ dish: Dish) { table?.send(.serve(dish)) }

    func taste(n: Int, _ reaction: DishReaction) { table?.send(.taste(n: n, reaction)) }

    func handle(_ event: KitchenEvent) {
        switch event {
        case .served(let dish): serve(dish)
        case .tasted(let n, let reaction): taste(n: n, reaction)
        case .kept: break
        }
    }

    private var open: TableMachine.Table? {
        guard case .table(let table) = table?.state else { return nil }
        return table
    }

    var waiting: [TableMachine.Served] { open?.waiting ?? [] }
    var mine: [TableMachine.Served] { open?.mine ?? [] }
    var tasted: [TableMachine.Served] { open?.tasted ?? [] }

    /// Eight lowercase hex digits: move ids are `<salt>-<round>-<n>`, at most 40 characters of `[a-z0-9-]`.
    private static func salt() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8))
    }

    private static func tableClient(_ client: PuzzleClient) -> KitchenTableClient {
        KitchenTableClient(
            fetch: {
                switch await client.fetch(.kitchen) {
                case .success(let round): .success(round)
                case .failure: .failure(TableUnreachable())
                }
            },
            send: { round, move, handsOver in await client.send(.kitchen, round, move, handsOver) })
    }
}
