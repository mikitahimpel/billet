import KitchenInterface
import RealityKit
import UIKit

/// The cooking kitchen in the corner (`CookingKitchenLayout`): its furniture merged per material, the two walls with
/// their ceiling fade, and baked contact blobs. Nothing in it moves; the steps bring their own props.
enum CookingKitchen {
    /// Where she sits while the pair cooks: on the floor right of the island, facing the player, high enough to
    /// look over its top, and far enough right that the hob's close frame leaves her out rather than cut at its edge.
    static let catSeat = SIMD3<Float>(0.42, TabletopRoom.floorTop + 0.003, 0.1)

    /// The corner frame's origin in the pivot: the layout's y is up from the floor's top.
    static func lift(_ point: SIMD3<Float>) -> SIMD3<Float> { point + [0, TabletopRoom.floorTop, 0] }

    @discardableResult
    static func build(in pivot: Entity, floorTop: Float, owned: Set<Appliance>) -> Entity {
        let root = pivot.group()
        root.box(3, 0.04, 3, r: 0.002, Clay.matte(0xCDB48F, roughness: 0.8), at: [0, -0.02, 0])
        let k = root.group(at: [0, floorTop, 0])
        var batch = MeshBatch()
        CookingKitchenLayout.build(into: &batch, owned: owned)
        batch.commit(into: k)
        let back = CookingKitchenLayout.backZ
        let tone = (top: KitchenTone.wallTop, bottom: KitchenTone.wall)
        k.fadedWall(from: [-0.9, 1.4], to: [-0.9, back], height: 1.6, top: tone.top, bottom: tone.bottom)
        k.fadedWall(from: [-0.9, back], to: [0.9, back], height: 1.6, top: tone.top, bottom: tone.bottom)
        for (at, width, depth) in CookingKitchenLayout.blobs {
            k.contactBlob(at: at, width: width, depth: depth, lift: 0.0026)
        }
        for fixture in CookingKitchenLayout.fixtures(owned: owned) {
            let model = KitchenArt.parts(fixture.asset, fixture.parts)
            model.name = fixtureName(fixture.name)
            model.position = fixture.frame.point(.zero)
            model.orientation = fixture.frame.rotation(fixture.tilt)
            k.addChild(model)
        }
        // The oven's window and the blender's jar are glass: what bakes and blends shows through.
        k.findEntity(named: fixtureName("oven"))?.kitchenPart("window")?.kitchenOpacity(0.45)
        k.findEntity(named: fixtureName("blender"))?.kitchenPart("jar")?.kitchenOpacity(0.4)
        return root
    }

    /// The name a fixed piece of the kitchen goes by, for a step to find it.
    static func fixtureName(_ name: String) -> String { "kitchen.\(name)" }
}

extension CookingKitchenLayout {
    /// One of the kitchen's baked models standing in it: which, where, and any turn of its own (the knife lies flat).
    struct Fixture {
        let name: String
        let asset: KitchenAsset
        let parts: [String]
        let frame: KitchenFrame
        var tilt = simd_quatf(angle: 0, axis: [0, 1, 0])
    }

    /// The tools and the bought appliances in their places; the steps find them by name to move their parts.
    static func fixtures(owned: Set<Appliance>) -> [Fixture] {
        var fixtures = [
            Fixture(name: "board", asset: .tool(.board), parts: ["board"], frame: board),
            // Lying on its side on the board's front edge, the edge toward the player.
            Fixture(name: "knife", asset: .tool(.knife), parts: ["knife"], frame: board.moved([0.03, 0.0015, 0.045]),
                    tilt: simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])),
            Fixture(name: "bowl", asset: .tool(.bowl), parts: ["bowl"],
                    frame: KitchenFrame(at: [0.04, counterTop, backZ + 0.07])),
            Fixture(name: "whisk", asset: .tool(.whisk), parts: ["whisk"],
                    frame: KitchenFrame(at: [0.04, counterTop + 0.006, backZ + 0.07])),
        ]
        let parts: [Appliance: [String]] = [
            .stove: ["hob", "ring0", "ring1", "knob0", "knob1"], .oven: ["body", "door", "window", "rack"],
            .mixer: ["body", "bowl", "beater", "knob"], .blender: ["base", "button", "jar", "lid", "blades"],
        ]
        for appliance in Appliance.allCases where owned.contains(appliance) {
            fixtures.append(Fixture(name: appliance.rawValue, asset: .appliance(appliance),
                                    parts: parts[appliance] ?? [], frame: spot(appliance)))
        }
        if owned.contains(.stove) {
            // Handle toward the back: to the left it would lie across the board, under the plate.
            fixtures.append(Fixture(name: "pan", asset: .tool(.pan), parts: ["pan"],
                                    frame: hob.moved([KitchenSizes.hobRings[0].x, 0.012, 0], yaw: .pi / 2)))
            fixtures.append(Fixture(name: "pot", asset: .tool(.pot), parts: ["pot", "lid"],
                                    frame: KitchenFrame(at: [0.16, counterTop, backZ + 0.07])))
        }
        return fixtures
    }
}
