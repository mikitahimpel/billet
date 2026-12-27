import KitchenInterface
import simd

/// The cooking kitchen's furniture in the corner's frame (metres, x across, z toward the player, y up from the
/// floor's top): a counter run along the back wall with a sink, a shelf and a window; the island in front where every
/// step is played, its board on the left and its hob on the right; the oven, the mixer and the blender on the back
/// counter once bought; her stool on the right and the small table on the left where dishes for you wait.
///
/// An appliance the pair has not bought leaves plain counter where it would stand, so a new kitchen looks finished.
enum CookingKitchenLayout {
    typealias Tone = KitchenTone

    static let backZ: Float = -0.42
    static let counterDepth: Float = 0.14
    static let counterTop: Float = 0.204
    static let runFrom: Float = -0.7
    static let runTo: Float = 0.7

    static let island = KitchenFrame(at: [0, 0, -0.08])
    static var islandTop: Float { KitchenProps.islandSize.y }
    /// Where the steps are played, on the island's top.
    static var board: KitchenFrame { island.moved([-0.1, islandTop, 0.01]) }
    static var hob: KitchenFrame { island.moved([0.11, islandTop - 0.008, 0.0]) }
    static let stool = KitchenFrame(at: [0.34, 0, -0.04], yaw: -0.4)
    static let table = KitchenFrame(at: [-0.4, 0, 0.02])
    static var tableTop: Float { 0.132 }
    static var cloche: KitchenFrame { table.moved([0, tableTop, 0]) }

    static func spot(_ appliance: Appliance) -> KitchenFrame {
        let top = counterTop
        let z = backZ + counterDepth / 2
        switch appliance {
        case .stove: return hob
        case .oven: return KitchenFrame(at: [0.36, top, z])
        case .mixer: return KitchenFrame(at: [-0.12, top, z + 0.005])
        case .blender: return KitchenFrame(at: [-0.26, top, z])
        }
    }

    static func build(into b: inout MeshBatch, owned: Set<Appliance>) {
        floor(&b)
        rug(&b)
        backRun(&b)
        window(&b)
        KitchenProps.add(.shelf, to: &b, in: KitchenFrame(at: [-0.36, 0.44, backZ]))
        pendant(&b)
        KitchenProps.add(.island, to: &b, in: island)
        KitchenProps.add(.tool(.board), to: &b, in: board)
        KitchenProps.add(.tool(.knife), to: &b, in: board.moved([0.01, KitchenProps.boardTop, 0.075]))
        for appliance in Appliance.allCases where owned.contains(appliance) {
            KitchenProps.add(.appliance(appliance), to: &b, in: spot(appliance))
        }
        if owned.contains(.stove) {
            KitchenProps.add(.tool(.pan), to: &b, in: hob.moved([KitchenProps.hobRings[0].x, 0.012, 0]))
            KitchenProps.add(.tool(.pot), to: &b, in: KitchenFrame(at: [0.16, counterTop, backZ + 0.07]))
        }
        KitchenProps.add(.stool, to: &b, in: stool)
        KitchenProps.add(.table, to: &b, in: table)
        KitchenProps.add(.chair, to: &b, in: table.moved([-0.08, 0, -0.1], yaw: 0.5))
        KitchenProps.add(.tool(.bowl), to: &b, in: KitchenFrame(at: [0.04, counterTop, backZ + 0.07]))
        KitchenProps.add(.tool(.whisk), to: &b, in: KitchenFrame(at: [0.04, counterTop + 0.006, backZ + 0.07]))
    }

    /// The contact blobs under what stands on the floor: centre, width, depth.
    static let blobs: [(SIMD3<Float>, Float, Float)] = [
        ([0, 0, backZ + 0.075], 1.5, 0.2), ([0, 0, -0.08], 0.62, 0.3), ([0.34, 0, -0.04], 0.13, 0.13),
        ([-0.4, 0, 0.02], 0.2, 0.2),
    ]

    private static func floor(_ b: inout MeshBatch) {
        let tones: [UInt32] = [0xD9AE78, 0xCFA26A, 0xE0B884]
        let seam: UInt32 = 0xB98A5E
        let width: Float = 0.07
        let top: Float = 0.0018
        var z = backZ
        var row = 0
        while z < 1.8 {
            b.box([1.8, 0.0016, width - 0.003], at: [0, 0.0008 - top, z + width / 2], tones[row % 3], roughness: 0.75)
            b.box([1.8, top, 0.003], at: [0, top / 2 - top, z + width], seam, roughness: 0.9)
            z += width
            row += 1
        }
    }

    private static func rug(_ b: inout MeshBatch) {
        let center = SIMD3<Float>(0, 0, 0.12)
        b.box([0.7, 0.003, 0.28], at: center + [0, 0.0015, 0], 0xE9C9A0, roughness: 1)
        b.box([0.64, 0.0034, 0.22], at: center + [0, 0.0017, 0], 0xF3E6D2, roughness: 1)
        for z: Float in [-0.08, 0.08] {
            b.box([0.6, 0.0038, 0.012], at: center + [0, 0.0019, z], Tone.sage, roughness: 1)
        }
    }

    private static func backRun(_ b: inout MeshBatch) {
        let length = runTo - runFrom
        let middle = (runFrom + runTo) / 2
        b.box([length, 0.014, counterDepth + 0.01], at: [middle, counterTop - 0.007, backZ + (counterDepth + 0.01) / 2],
              Tone.wood, roughness: 0.6)
        b.box([length, 0.014, 0.1], at: [middle, 0.007, backZ + 0.06], Tone.walnut, roughness: 0.9)
        var x = runFrom + 0.07
        while x < runTo {
            let height = counterTop - 0.028
            b.box([0.14, height, counterDepth - 0.01], at: [x, 0.014 + height / 2, backZ + counterDepth / 2], Tone.oat)
            b.box([0.128, height - 0.02, 0.008], at: [x, 0.014 + height / 2, backZ + counterDepth - 0.004], Tone.sage,
                  roughness: 0.6)
            b.box([0.05, 0.005, 0.008], at: [x, counterTop - 0.04, backZ + counterDepth + 0.002], Tone.steel,
                  roughness: 0.3)
            x += 0.14
        }
        // Tiles up to the window's sill, with grout lines.
        b.box([length, 0.07, 0.006], at: [middle, counterTop + 0.035, backZ + 0.003], 0xCFE0D2, roughness: 0.35)
        for line in 0..<3 {
            b.box([length, 0.0016, 0.0075], at: [middle, counterTop + 0.018 + Float(line) * 0.018, backZ + 0.003],
                  Tone.cream, roughness: 0.6)
        }
        // The sink, a little left of the middle.
        let sink = SIMD3<Float>(0.18 + 0.12, counterTop, backZ + 0.075)
        b.box([0.15, 0.003, 0.1], at: sink + [-0.3, 0.0008, 0], Tone.steel, roughness: 0.25)
        b.box([0.125, 0.004, 0.078], at: sink + [-0.3, 0.003, 0], Tone.steelDark, roughness: 0.3)
        b.cylinder(height: 0.07, radius: 0.005, at: sink + [-0.3, 0.035, -0.055], Tone.steel, roughness: 0.2)
        b.cylinder(height: 0.05, radius: 0.004, at: sink + [-0.3, 0.07, -0.03], rotation: .x(.pi / 2), Tone.steel,
                   roughness: 0.2)
    }

    private static func window(_ b: inout MeshBatch) {
        let c = SIMD3<Float>(0.14, 0.42, backZ)
        let w: Float = 0.3, h: Float = 0.22
        b.box([w + 0.03, h + 0.03, 0.01], at: c + [0, 0, 0.005], Tone.cream, roughness: 0.5)
        b.box([w, h, 0.012], at: c + [0, 0, 0.006], 0xFFE2B0, roughness: 0.2)
        b.box([0.008, h, 0.016], at: c + [0, 0, 0.008], Tone.cream, roughness: 0.5)
        b.box([w, 0.008, 0.016], at: c + [0, 0.02, 0.008], Tone.cream, roughness: 0.5)
        b.box([w + 0.06, 0.012, 0.045], at: c + [0, -h / 2 - 0.016, 0.022], Tone.cream, roughness: 0.5)
        // The plant stands at the sill's right end, clear of the tap below its left half.
        let pot = c + SIMD3<Float>(0.11, -h / 2 - 0.01, 0.03)
        b.cylinder(height: 0.03, radius: 0.017, at: pot + [0, 0.015, 0], 0xC7744A, roughness: 0.7)
        for i in 0..<5 {
            let t = Float(i) / 4 - 0.5
            b.box([0.01, 0.05, 0.004], at: pot + [t * 0.04, 0.05, 0], rotation: .z(-t * 0.9),
                  i % 2 == 0 ? 0x6F8A4E : 0x93A86A, roughness: 0.8)
        }
    }

    private static func pendant(_ b: inout MeshBatch) {
        let at = SIMD3<Float>(-0.02, 0.5, -0.1)
        b.cylinder(height: 1.4, radius: 0.0012, at: at + [0, 0.7, 0], Tone.charcoal)
        b.lathe([[0, 0.05], [0.012, 0.048], [0.02, 0.03], [0.042, 0.002], [0.044, 0]], at: at, Tone.coral,
                roughness: 0.4, sides: 22)
        b.sphere(radius: 0.012, at: at + [0, -0.004, 0], 0xFFE9B8, roughness: 0.3)
    }
}
