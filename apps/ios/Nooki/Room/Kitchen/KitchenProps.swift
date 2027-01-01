import KitchenInterface
import simd

/// The cooking kitchen's furniture as clay geometry, each in its own frame: its base's middle at the origin, its front
/// toward +z. Sizes are the room's, where the cat is about 0.2 m tall, so the island is knee-high to her.
enum KitchenProps {
    typealias Tone = KitchenTone

    static func add(_ prop: KitchenProp, to b: inout MeshBatch, in f: KitchenFrame) {
        switch prop {
        case .island: island(&b, f)
        case .table: table(&b, f)
        case .chair: chair(&b, f)
        case .stool: stool(&b, f)
        case .shelf: shelf(&b, f)
        }
    }

    // MARK: Furniture

    static let islandSize = SIMD3<Float>(0.56, 0.1, 0.24)

    /// The low island she watches from beside: the board, the hob and the oven's place are on it.
    private static func island(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let s = islandSize
        b.box([s.x, 0.014, s.z], at: f.point([0, s.y - 0.007, 0]), rotation: f.rotation(), Tone.stone,
              roughness: 0.45)
        b.box([s.x - 0.02, s.y - 0.024, s.z - 0.03], at: f.point([0, (s.y - 0.014) / 2 + 0.005, 0]), rotation: f.rotation(),
              Tone.oat, roughness: 0.8)
        b.box([s.x - 0.02, 0.01, s.z - 0.04], at: f.point([0, 0.005, 0]), rotation: f.rotation(), Tone.walnut, roughness: 0.9)
        // Doors on the side facing the player, with knobs.
        let doors = 4
        let width = (s.x - 0.03) / Float(doors)
        for i in 0..<doors {
            let x = -s.x / 2 + 0.015 + width * (Float(i) + 0.5)
            b.box([width - 0.008, s.y - 0.04, 0.006], at: f.point([x, s.y / 2, s.z / 2 - 0.012]), rotation: f.rotation(),
                  Tone.sage, roughness: 0.6)
            b.sphere(radius: 0.004, at: f.point([x + (i % 2 == 0 ? 1 : -1) * (width / 2 - 0.014), s.y - 0.032,
                                                 s.z / 2 - 0.007]), Tone.steel, roughness: 0.3)
        }
    }

    private static func table(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.cylinder(height: 0.012, radius: 0.09, at: f.point([0, 0.124, 0]), rotation: f.rotation(), Tone.wood,
                   roughness: 0.6, sides: 28)
        b.cylinder(height: 0.002, radius: 0.084, at: f.point([0, 0.131, 0]), rotation: f.rotation(), Tone.cream,
                   roughness: 1, sides: 28)
        b.lathe([[0.04, 0], [0.034, 0.008], [0.012, 0.016], [0.01, 0.1], [0.024, 0.118]], at: f.point(.zero),
                rotation: f.rotation(), Tone.woodDark, roughness: 0.6, sides: 16)
    }

    private static func chair(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.box([0.07, 0.01, 0.066], at: f.point([0, 0.076, 0]), rotation: f.rotation(), Tone.wood, roughness: 0.6)
        b.box([0.064, 0.006, 0.06], at: f.point([0, 0.083, 0]), rotation: f.rotation(), Tone.coral, roughness: 0.95)
        for x: Float in [-0.028, 0.028] {
            for z: Float in [-0.026, 0.026] {
                b.box([0.007, 0.072, 0.007], at: f.point([x, 0.036, z]), rotation: f.rotation(), Tone.woodDark,
                      roughness: 0.7)
            }
            b.box([0.007, 0.07, 0.007], at: f.point([x, 0.115, -0.03]), rotation: f.rotation(.x(-0.08)), Tone.woodDark,
                  roughness: 0.7)
        }
        b.box([0.066, 0.024, 0.008], at: f.point([0, 0.138, -0.033]), rotation: f.rotation(.x(-0.08)), Tone.wood,
              roughness: 0.6)
    }

    static let stoolTop: Float = 0.128

    private static func stool(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.cylinder(height: 0.012, radius: 0.05, at: f.point([0, 0.114, 0]), rotation: f.rotation(), Tone.wood,
                   roughness: 0.6, sides: 20)
        b.cylinder(height: 0.008, radius: 0.045, at: f.point([0, 0.124, 0]), rotation: f.rotation(), Tone.coral,
                   roughness: 0.95, sides: 20)
        for i in 0..<4 {
            let a = Float(i) * .pi / 2 + .pi / 4
            b.box([0.008, 0.11, 0.008], at: f.point([cos(a) * 0.033, 0.055, sin(a) * 0.033]),
                  rotation: f.rotation(.z(-cos(a) * 0.12) * .x(sin(a) * 0.12)), Tone.woodDark, roughness: 0.7)
        }
        b.torus(radius: 0.036, tube: 0.003, at: f.point([0, 0.04, 0]), rotation: f.rotation(), Tone.woodDark,
                roughness: 0.7, sides: 16, segments: 5)
    }

    /// An open wall shelf of jars and stacked plates, for the back wall.
    private static func shelf(_ b: inout MeshBatch, _ f: KitchenFrame) {
        for y: Float in [0, 0.09] {
            b.box([0.3, 0.01, 0.06], at: f.point([0, y, 0.03]), rotation: f.rotation(), Tone.wood, roughness: 0.6)
            for x: Float in [-0.12, 0.12] {
                b.box([0.008, 0.03, 0.012], at: f.point([x, y - 0.02, 0.008]), rotation: f.rotation(), Tone.walnut)
            }
        }
        let jars: [(Float, UInt32, Float)] = [
            (-0.11, Tone.oat, 0.05), (-0.07, Tone.coral, 0.04), (-0.03, Tone.sage, 0.056),
        ]
        for (x, tone, height) in jars {
            b.cylinder(height: height, radius: 0.016, at: f.point([x, 0.005 + height / 2, 0.032]), rotation: f.rotation(),
                       tone, roughness: 0.3)
            b.cylinder(height: 0.008, radius: 0.017, at: f.point([x, 0.009 + height, 0.032]), rotation: f.rotation(),
                       Tone.woodDark, roughness: 0.6)
        }
        for i in 0..<4 {
            shelfPlate(&b, f.moved([0.07, 0.005 + Float(i) * 0.0075, 0.03]))
        }
        for i in 0..<3 {
            let x = -0.09 + Float(i) * 0.06
            b.lathe([[0, 0], [0.02, 0], [0.026, 0.022], [0.022, 0.022], [0.016, 0.004], [0, 0.004]],
                    at: f.point([x, 0.095, 0.03]), rotation: f.rotation(), [Tone.cream, Tone.coral, Tone.sage][i],
                    roughness: 0.4, sides: 18)
        }
    }

    /// A small plate for the shelf's stack.
    private static func shelfPlate(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r: Float = 0.055
        b.lathe([[0, 0.001], [r * 0.6, 0.001], [r * 0.66, 0.0035], [r * 0.95, 0.0075], [r, 0.009]],
                at: f.point(.zero), rotation: f.rotation(), 0xFBF5EA, roughness: 0.35, sides: 28)
        b.lathe([[r, 0.009], [r * 0.97, 0.0092], [r * 0.7, 0.0052], [r * 0.62, 0.0028], [0, 0.0028]],
                at: f.point(.zero), rotation: f.rotation(), Tone.cream, roughness: 0.3, sides: 28)
    }
}

/// The kitchen's furniture, for the contact sheets and the scene's placements. Tools, appliances and food are baked
/// models (`KitchenArt`).
enum KitchenProp: Hashable, CaseIterable {
    case island, table, chair, stool, shelf

    var title: String {
        switch self {
        case .island: "Island"
        case .table: "Table"
        case .chair: "Chair"
        case .stool: "Stool"
        case .shelf: "Shelf"
        }
    }
}
