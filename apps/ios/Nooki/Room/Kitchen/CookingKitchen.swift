import KitchenInterface
import RealityKit
import UIKit

/// The cooking kitchen in the corner (`CookingKitchenLayout`): its furniture merged per material, the two walls with
/// their ceiling fade, and baked contact blobs. Nothing in it moves; the steps bring their own props.
enum CookingKitchen {
    /// Where she sits while the pair cooks: on the floor right of the island, facing the player, high enough to
    /// look over its top.
    static let catSeat = SIMD3<Float>(0.3, TabletopRoom.floorTop + 0.003, 0.1)

    /// The corner frame's origin in the pivot: the layout's y is up from the floor's top.
    static func lift(_ point: SIMD3<Float>) -> SIMD3<Float> { point + [0, TabletopRoom.floorTop, 0] }

    @discardableResult
    static func build(in pivot: Entity, floorTop: Float, owned: Set<Appliance>) -> Entity {
        let root = pivot.group()
        root.box(3, 0.04, 3, r: 0.002, Clay.matte(0xD9AE78, roughness: 0.8), at: [0, -0.02, 0])
        let k = root.group(at: [0, floorTop, 0])
        var batch = MeshBatch()
        CookingKitchenLayout.build(into: &batch, owned: owned)
        batch.commit(into: k)
        let back = CookingKitchenLayout.backZ
        k.fadedWall(from: [-0.9, 1.4], to: [-0.9, back], height: 1.6, top: 0xD2B08A, bottom: 0xF6E6D0)
        k.fadedWall(from: [-0.9, back], to: [0.9, back], height: 1.6, top: 0xD2B08A, bottom: 0xF6E6D0)
        for (at, width, depth) in CookingKitchenLayout.blobs {
            k.contactBlob(at: at, width: width, depth: depth, lift: 0.0026)
        }
        return root
    }
}
