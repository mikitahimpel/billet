import DecorInterface
import RealityKit
import Testing

@testable import Billet

/// What keeps the pieces a player stands in the room cheap: each light model is one small mesh, so a full room
/// stays inside the draw budget of a phone.
@MainActor
struct DecorBudgetTests {
    private func counts(_ entity: Entity) -> (triangles: Int, parts: Int) {
        var triangles = 0, parts = 0
        func visit(_ entity: Entity) {
            if let mesh = entity.components[ModelComponent.self]?.mesh {
                for model in mesh.contents.models {
                    for part in model.parts {
                        parts += 1
                        triangles += (part.triangleIndices?.count ?? 0) / 3
                    }
                }
            }
            entity.children.forEach(visit)
        }
        visit(entity)
        return (triangles, parts)
    }

    @Test(arguments: DecorItem.all.filter { !$0.isBase })
    func everyPieceFitsItsBudget(item: DecorItem) async throws {
        let model = try await Entity(named: item.assetName, in: .main)
        let (triangles, parts) = counts(model)
        #expect(triangles > 0)
        #expect(triangles <= DecorItem.triangleBudget, "\(item.id) has \(triangles) triangles")
        #expect(parts <= DecorItem.partBudget, "\(item.id) has \(parts) parts")
    }

    /// The room's own pieces were one model of about this many triangles before they were split; split they stay
    /// under it.
    @Test func theRoomsOwnPiecesAreNoHeavierThanTheModelTheyCameFrom() async throws {
        var triangles = 0
        for item in DecorItem.baseItems(in: .living) {
            triangles += counts(try await Entity(named: item.assetName, in: .main)).triangles
        }
        #expect(triangles > 0)
        #expect(triangles <= 284_000, "\(triangles) triangles")
    }

    @Test func aFullRoomStaysInTheWholeBudget() {
        #expect(DecorLayout.maxPlaced * DecorItem.triangleBudget <= 40_000)
    }

    /// Twelve light pieces, which a Plus room takes by itself. Twelve cost 6 CPU points on the Simulator only at full
    /// detail (up to 145k triangles and 10 parts each, PR #668), before the light models; at 5,000 they come to under
    /// half the living room's own 141k (docs/perf/idle-world-heat.md). Pieces placed from the closet were never held
    /// to either cap.
    private static let plusRoomTriangles = 60_000

    @Test func aFullPlusRoomStaysInItsBudget() {
        #expect(DecorLayout.plusMaxPlaced * DecorItem.triangleBudget <= Self.plusRoomTriangles)
    }
}
