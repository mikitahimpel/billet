import KitchenInterface
import simd

/// Every cooking tool, appliance and piece of kitchen furniture as clay geometry, each in its own frame: its base's
/// middle at the origin, its front toward +z. Sizes are the room's, where the cat is about 0.2 m tall, so a tomato is
/// a few centimetres and the island is knee-high to her.
enum KitchenProps {
    typealias Tone = KitchenTone

    static func add(_ prop: KitchenProp, to b: inout MeshBatch, in f: KitchenFrame) {
        switch prop {
        case .tool(let tool): add(tool, to: &b, in: f)
        case .appliance(let appliance): add(appliance, to: &b, in: f)
        case .island: island(&b, f)
        case .table: table(&b, f)
        case .chair: chair(&b, f)
        case .stool: stool(&b, f)
        case .shelf: shelf(&b, f)
        }
    }

    // MARK: Tools

    static func add(_ tool: KitchenTool, to b: inout MeshBatch, in f: KitchenFrame) {
        switch tool {
        case .board: board(&b, f)
        case .knife: knife(&b, f)
        case .bowl: bowl(&b, f)
        case .whisk: whisk(&b, f)
        case .plate: plate(&b, f)
        case .glass: glass(&b, f)
        case .pan: pan(&b, f)
        case .pot: pot(&b, f)
        case .spatula: spatula(&b, f)
        case .cloche: cloche(&b, f)
        case .tray: tray(&b, f)
        }
    }

    static let boardTop: Float = 0.012

    private static func board(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.box([0.17, 0.01, 0.11], at: f.point([0, 0.005, 0]), rotation: f.rotation(), Tone.wood, roughness: 0.7)
        b.box([0.164, 0.002, 0.104], at: f.point([0, 0.011, 0]), rotation: f.rotation(), 0xD6A97C, roughness: 0.75)
        // A handle tab with its hanging hole.
        b.box([0.03, 0.01, 0.034], at: f.point([0.098, 0.005, 0]), rotation: f.rotation(), Tone.wood, roughness: 0.7)
        b.cylinder(height: 0.0104, radius: 0.005, at: f.point([0.104, 0.005, 0]), rotation: f.rotation(), Tone.woodDark)
        // Two grain lines.
        for z: Float in [-0.022, 0.026] {
            b.box([0.12, 0.0006, 0.002], at: f.point([-0.01, 0.0121, z]), rotation: f.rotation(), 0xC4946A, roughness: 0.8)
        }
    }

    private static func knife(_ b: inout MeshBatch, _ f: KitchenFrame) {
        // Lying flat, edge toward the player, the blade to the left.
        b.box([0.06, 0.002, 0.018], at: f.point([-0.024, 0.0012, 0]), rotation: f.rotation(), Tone.steel, roughness: 0.2)
        b.box([0.018, 0.002, 0.012], at: f.point([-0.06, 0.0012, -0.003]), rotation: f.rotation(), Tone.steel,
              roughness: 0.2)
        b.box([0.05, 0.0014, 0.004], at: f.point([-0.026, 0.0014, 0.008]), rotation: f.rotation(), 0xF2F6F8, roughness: 0.1)
        b.box([0.004, 0.006, 0.02], at: f.point([0.008, 0.003, 0]), rotation: f.rotation(), Tone.steelDark, roughness: 0.3)
        b.box([0.042, 0.009, 0.014], at: f.point([0.031, 0.0045, 0]), rotation: f.rotation(), Tone.walnut, roughness: 0.6)
        for x: Float in [0.02, 0.042] {
            b.cylinder(height: 0.0096, radius: 0.0016, at: f.point([x, 0.0045, 0]), rotation: f.rotation(), Tone.steel,
                       roughness: 0.3, sides: 8)
        }
    }

    static let bowlRadius: Float = 0.045
    static let bowlHeight: Float = 0.034

    private static func bowl(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = bowlRadius, h = bowlHeight
        b.lathe([[0, 0], [r * 0.5, 0], [r * 0.56, 0.003], [r * 0.85, h * 0.45], [r, h], [r * 1.04, h + 0.002]],
                at: f.point(.zero), rotation: f.rotation(), Tone.cream, roughness: 0.45, sides: 24)
        b.lathe([[r * 1.04, h + 0.002], [r * 0.93, h + 0.002], [r * 0.78, h * 0.5], [r * 0.4, 0.006], [0, 0.005]],
                at: f.point(.zero), rotation: f.rotation(), Tone.coral, roughness: 0.4, sides: 24)
        b.torus(radius: r * 0.985, tube: 0.0022, at: f.point([0, h + 0.002, 0]), rotation: f.rotation(), Tone.cream,
                roughness: 0.45, sides: 24, segments: 6)
    }

    private static func whisk(_ b: inout MeshBatch, _ f: KitchenFrame) {
        // Standing in a bowl, handle up and leaning back a little.
        let lean = f.tilted(.x(-0.25))
        b.cylinder(height: 0.06, radius: 0.0045, at: lean.point([0, 0.085, 0]), rotation: lean.rotation(), Tone.coral,
                   roughness: 0.5, sides: 10)
        b.cylinder(height: 0.006, radius: 0.0055, at: lean.point([0, 0.054, 0]), rotation: lean.rotation(), Tone.steel,
                   roughness: 0.25, sides: 10)
        for i in 0..<4 {
            let yaw = Float(i) * .pi / 4
            b.torus(radius: 0.012, tube: 0.0008, at: lean.point([0, 0.028, 0]),
                    rotation: lean.rotation(.y(yaw) * .x(.pi / 2)), scale: [0.9, 1, 2.1], Tone.steel, roughness: 0.25,
                    sides: 20, segments: 4)
        }
    }

    static let plateRadius: Float = 0.055

    private static func plate(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = plateRadius
        b.lathe([[0, 0.001], [r * 0.6, 0.001], [r * 0.66, 0.0035], [r * 0.95, 0.0075], [r, 0.009]],
                at: f.point(.zero), rotation: f.rotation(), 0xFBF5EA, roughness: 0.35, sides: 28)
        b.lathe([[r, 0.009], [r * 0.97, 0.0092], [r * 0.7, 0.0052], [r * 0.62, 0.0028], [0, 0.0028]],
                at: f.point(.zero), rotation: f.rotation(), Tone.cream, roughness: 0.3, sides: 28)
        b.torus(radius: r * 0.82, tube: 0.0007, at: f.point([0, 0.0068, 0]), rotation: f.rotation(), Tone.coral,
                roughness: 0.4, sides: 28, segments: 4)
    }

    static let glassHeight: Float = 0.07

    private static func glass(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let h = glassHeight
        b.lathe([[0, 0], [0.019, 0], [0.02, 0.004], [0.022, h * 0.5], [0.025, h]], at: f.point(.zero),
                rotation: f.rotation(), Tone.glass, roughness: 0.08, sides: 22)
        b.lathe([[0.025, h], [0.023, h], [0.02, h * 0.5], [0.018, 0.006], [0, 0.006]], at: f.point(.zero),
                rotation: f.rotation(), 0xC9DEE3, roughness: 0.08, sides: 22)
    }

    static let panRadius: Float = 0.05

    private static func pan(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = panRadius
        b.lathe([[0, 0], [r * 0.82, 0], [r * 0.92, 0.004], [r, 0.014], [r * 1.02, 0.015]], at: f.point(.zero),
                rotation: f.rotation(), Tone.charcoal, roughness: 0.35, sides: 24)
        b.lathe([[r * 1.02, 0.015], [r * 0.96, 0.015], [r * 0.88, 0.005], [0, 0.004]], at: f.point(.zero),
                rotation: f.rotation(), Tone.slate, roughness: 0.3, sides: 24)
        b.box([0.07, 0.006, 0.012], at: f.point([r + 0.034, 0.012, 0]), rotation: f.rotation(.z(0.12)), Tone.walnut,
              roughness: 0.6)
        b.box([0.014, 0.005, 0.01], at: f.point([r + 0.002, 0.01, 0]), rotation: f.rotation(), Tone.charcoal,
              roughness: 0.4)
    }

    static let potRadius: Float = 0.04
    static let potHeight: Float = 0.05

    private static func pot(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = potRadius, h = potHeight
        b.lathe([[0, 0], [r * 0.9, 0], [r, 0.004], [r, h], [r * 1.04, h + 0.002]], at: f.point(.zero),
                rotation: f.rotation(), Tone.coral, roughness: 0.35, sides: 24)
        b.lathe([[r * 1.04, h + 0.002], [r * 0.94, h + 0.002], [r * 0.94, 0.006], [0, 0.006]], at: f.point(.zero),
                rotation: f.rotation(), 0x7A4A3A, roughness: 0.6, sides: 24)
        for side: Float in [-1, 1] {
            b.box([0.014, 0.006, 0.012], at: f.point([side * (r + 0.006), h - 0.008, 0]), rotation: f.rotation(),
                  Tone.walnut, roughness: 0.6)
        }
    }

    /// The pot's lid, apart, so a game can lift it.
    static func potLid(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = potRadius
        b.lathe([[0, 0.012], [r * 0.5, 0.01], [r * 0.95, 0.003], [r * 1.05, 0], [r * 1.05, -0.002], [0, -0.002]],
                at: f.point(.zero), rotation: f.rotation(), Tone.terracotta, roughness: 0.35, sides: 24)
        b.sphere(radius: 0.006, at: f.point([0, 0.015, 0]), Tone.cream, roughness: 0.4)
    }

    private static func spatula(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.box([0.07, 0.006, 0.01], at: f.point([0.035, 0.003, 0]), rotation: f.rotation(), Tone.woodDark, roughness: 0.6)
        b.box([0.036, 0.002, 0.032], at: f.point([-0.016, 0.0012, 0]), rotation: f.rotation(), Tone.coral, roughness: 0.5)
        for z: Float in [-0.008, 0, 0.008] {
            b.box([0.022, 0.0024, 0.002], at: f.point([-0.02, 0.0014, z]), rotation: f.rotation(), 0xC96F4A)
        }
    }

    static let clocheRadius: Float = 0.06

    private static func cloche(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let r = clocheRadius
        var dome: [SIMD2<Float>] = []
        for i in 0...10 {
            let a = Float(i) / 10 * .pi / 2
            dome.append([r * cos(a), 0.004 + r * 0.82 * sin(a)])
        }
        b.lathe(dome, at: f.point(.zero), rotation: f.rotation(), Tone.steel, roughness: 0.18, sides: 28)
        b.torus(radius: r, tube: 0.003, at: f.point([0, 0.004, 0]), rotation: f.rotation(), Tone.steelDark,
                roughness: 0.25, sides: 28, segments: 6)
        b.cylinder(height: 0.008, radius: 0.004, at: f.point([0, r * 0.82 + 0.008, 0]), rotation: f.rotation(),
                   Tone.steelDark, roughness: 0.25, sides: 10)
        b.sphere(radius: 0.008, at: f.point([0, r * 0.82 + 0.016, 0]), Tone.coral, roughness: 0.4)
    }

    private static func tray(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.box([0.15, 0.003, 0.1], at: f.point([0, 0.0015, 0]), rotation: f.rotation(), Tone.slate, roughness: 0.35)
        for (size, at) in [(SIMD3<Float>(0.15, 0.008, 0.004), SIMD3<Float>(0, 0.004, 0.048)),
                           (SIMD3<Float>(0.15, 0.008, 0.004), SIMD3<Float>(0, 0.004, -0.048)),
                           (SIMD3<Float>(0.004, 0.008, 0.1), SIMD3<Float>(0.073, 0.004, 0)),
                           (SIMD3<Float>(0.004, 0.008, 0.1), SIMD3<Float>(-0.073, 0.004, 0))] {
            b.box(size, at: f.point(at), rotation: f.rotation(), Tone.charcoal, roughness: 0.35)
        }
        b.box([0.142, 0.0008, 0.092], at: f.point([0, 0.0034, 0]), rotation: f.rotation(), 0xF3E6D2, roughness: 0.9)
    }

    // MARK: Appliances

    static func add(_ appliance: Appliance, to b: inout MeshBatch, in f: KitchenFrame) {
        switch appliance {
        case .stove: stove(&b, f)
        case .oven: oven(&b, f)
        case .mixer: mixer(&b, f)
        case .blender: blender(&b, f)
        }
    }

    static let hobRings: [SIMD3<Float>] = [[-0.045, 0.012, 0], [0.045, 0.012, 0]]
    static let stoveSize = SIMD3<Float>(0.2, 0.012, 0.12)

    /// A two-ring hob set into a worktop: its top at y 0.012, knobs on the front lip.
    private static func stove(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let size = stoveSize
        b.box([size.x + 0.01, 0.008, size.z + 0.01], at: f.point([0, 0.004, 0]), rotation: f.rotation(), Tone.cream,
              roughness: 0.5)
        b.box([size.x, 0.004, size.z], at: f.point([0, 0.01, 0]), rotation: f.rotation(), Tone.charcoal, roughness: 0.15)
        for ring in hobRings {
            b.torus(radius: 0.032, tube: 0.0018, at: f.point(ring), rotation: f.rotation(), Tone.slate, roughness: 0.3,
                    sides: 24, segments: 5)
            b.torus(radius: 0.02, tube: 0.0014, at: f.point(ring), rotation: f.rotation(), Tone.slate, roughness: 0.3,
                    sides: 20, segments: 5)
            b.cylinder(height: 0.001, radius: 0.008, at: f.point(ring), rotation: f.rotation(), 0x3A434C, roughness: 0.3)
        }
        b.box([size.x + 0.01, 0.02, 0.012], at: f.point([0, -0.002, size.z / 2 + 0.011]), rotation: f.rotation(),
              Tone.cream, roughness: 0.5)
        for x: Float in [-0.045, 0.045] {
            b.cylinder(height: 0.008, radius: 0.0075, at: f.point([x, -0.002, size.z / 2 + 0.019]),
                       rotation: f.rotation(.x(.pi / 2)), Tone.walnut, roughness: 0.5, sides: 14)
            b.box([0.002, 0.008, 0.002], at: f.point([x, 0.0005, size.z / 2 + 0.0235]), rotation: f.rotation(), Tone.cream)
        }
        b.sphere(radius: 0.0025, at: f.point([0, -0.002, size.z / 2 + 0.018]), Tone.ember, roughness: 0.3)
    }

    static let ovenSize = SIMD3<Float>(0.16, 0.13, 0.12)

    /// A small oven with a window, standing on its feet: the bake game watches the tray through the door.
    private static func oven(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let s = ovenSize
        b.box([s.x, s.y, s.z], at: f.point([0, s.y / 2 + 0.006, 0]), rotation: f.rotation(), Tone.sage, roughness: 0.55)
        b.box([s.x - 0.004, 0.006, s.z - 0.004], at: f.point([0, s.y + 0.009, 0]), rotation: f.rotation(), Tone.sageDeep,
              roughness: 0.5)
        // The door: a frame, a warm window, a bar handle.
        let door = SIMD3<Float>(0, 0.006 + s.y * 0.42, s.z / 2 + 0.003)
        b.box([s.x - 0.016, s.y * 0.66, 0.006], at: f.point(door), rotation: f.rotation(), Tone.cream, roughness: 0.5)
        b.box([s.x - 0.05, s.y * 0.4, 0.004], at: f.point(door + [0, -0.004, 0.0024]), rotation: f.rotation(), 0x3B2A22,
              roughness: 0.1)
        b.box([s.x - 0.056, s.y * 0.14, 0.0042], at: f.point(door + [0, -0.018, 0.0026]), rotation: f.rotation(),
              0xF2A65E, roughness: 0.4)
        b.cylinder(height: s.x - 0.04, radius: 0.004, at: f.point(door + [0, s.y * 0.27, 0.012]),
                   rotation: f.rotation(.z(.pi / 2)), Tone.steel, roughness: 0.2, sides: 10)
        for x: Float in [-(s.x - 0.04) / 2 + 0.004, (s.x - 0.04) / 2 - 0.004] {
            b.box([0.004, 0.004, 0.01], at: f.point(door + [x, s.y * 0.27, 0.007]), rotation: f.rotation(), Tone.steel,
                  roughness: 0.2)
        }
        // A strip of dials above the door.
        let strip = SIMD3<Float>(0, 0.006 + s.y * 0.87, s.z / 2 + 0.002)
        b.box([s.x - 0.016, s.y * 0.17, 0.004], at: f.point(strip), rotation: f.rotation(), Tone.oat, roughness: 0.5)
        for x: Float in [-0.045, 0.045] {
            b.cylinder(height: 0.006, radius: 0.007, at: f.point(strip + [x, 0, 0.004]), rotation: f.rotation(.x(.pi / 2)),
                       Tone.walnut, roughness: 0.5, sides: 14)
        }
        b.box([0.03, 0.008, 0.002], at: f.point(strip + [0, 0, 0.003]), rotation: f.rotation(), 0x2E3A2A, roughness: 0.2)
        for x: Float in [-s.x / 2 + 0.012, s.x / 2 - 0.012] {
            for z: Float in [-s.z / 2 + 0.012, s.z / 2 - 0.012] {
                b.cylinder(height: 0.006, radius: 0.005, at: f.point([x, 0.003, z]), rotation: f.rotation(), Tone.walnut,
                           sides: 10)
            }
        }
    }

    /// The oven's door alone, hinged at its foot, for the bake game to open.
    static let ovenDoorHinge = SIMD3<Float>(0, 0.006 + ovenSize.y * 0.09, ovenSize.z / 2 + 0.003)

    private static func mixer(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let body = Tone.coral
        b.box([0.07, 0.014, 0.11], at: f.point([0, 0.007, -0.005]), rotation: f.rotation(), body, roughness: 0.35)
        b.box([0.04, 0.1, 0.034], at: f.point([0, 0.06, -0.042]), rotation: f.rotation(), body, roughness: 0.35)
        // The head: a long rounded body reaching from the column's top over the bowl.
        b.cylinder(height: 0.08, radius: 0.022, at: f.point([0, 0.11, -0.006]), rotation: f.rotation(.x(.pi / 2)), body,
                   roughness: 0.35, sides: 20)
        b.sphere(radius: 0.022, at: f.point([0, 0.11, 0.034]), body, roughness: 0.35)
        b.sphere(radius: 0.022, at: f.point([0, 0.11, -0.046]), body, roughness: 0.35)
        b.cylinder(height: 0.012, radius: 0.009, at: f.point([0, 0.084, 0.022]), rotation: f.rotation(), Tone.steel,
                   roughness: 0.25)
        b.box([0.004, 0.012, 0.02], at: f.point([0.024, 0.112, -0.03]), rotation: f.rotation(), Tone.cream, roughness: 0.4)
        // The steel bowl and the beater inside.
        b.lathe([[0, 0], [0.018, 0], [0.034, 0.03], [0.038, 0.048], [0.04, 0.05]], at: f.point([0, 0.014, 0.02]),
                rotation: f.rotation(), Tone.steel, roughness: 0.2, sides: 24)
        b.lathe([[0.04, 0.05], [0.037, 0.05], [0.032, 0.03], [0.016, 0.004], [0, 0.004]], at: f.point([0, 0.014, 0.02]),
                rotation: f.rotation(), Tone.steelDark, roughness: 0.25, sides: 24)
        b.torus(radius: 0.014, tube: 0.0018, at: f.point([0, 0.05, 0.02]), rotation: f.rotation(.x(.pi / 2)),
                scale: [1, 1, 1.4], Tone.steel, roughness: 0.25, sides: 18, segments: 4)
    }

    /// The blender's jar alone, so the blend game can shake it and fill it.
    static let blenderJarBase: Float = 0.04
    static let blenderJarHeight: Float = 0.1

    private static func blender(_ b: inout MeshBatch, _ f: KitchenFrame) {
        b.lathe([[0, 0], [0.04, 0], [0.042, 0.004], [0.036, 0.04], [0, 0.04]], at: f.point(.zero), rotation: f.rotation(),
                Tone.cream, roughness: 0.4, sides: 4)
        b.box([0.034, 0.012, 0.004], at: f.point([0, 0.022, 0.026]), rotation: f.rotation(.x(-0.15)), Tone.slate,
              roughness: 0.3)
        for x: Float in [-0.008, 0.008] {
            b.cylinder(height: 0.004, radius: 0.004, at: f.point([x, 0.022, 0.029]), rotation: f.rotation(.x(.pi / 2 - 0.15)),
                       x < 0 ? Tone.ember : Tone.sage, roughness: 0.3, sides: 10)
        }
        jar(&b, f.moved([0, blenderJarBase, 0]))
    }

    static func jar(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let h = blenderJarHeight
        b.lathe([[0, 0], [0.026, 0], [0.028, 0.006], [0.034, h], [0.036, h + 0.002]], at: f.point(.zero),
                rotation: f.rotation(), Tone.glass, roughness: 0.08, sides: 4)
        b.lathe([[0.036, h + 0.002], [0.032, h + 0.002], [0.026, 0.008], [0, 0.008]], at: f.point(.zero),
                rotation: f.rotation(), 0xC9DEE3, roughness: 0.08, sides: 4)
        b.box([0.05, 0.008, 0.05], at: f.point([0, h + 0.006, 0]), rotation: f.rotation(.y(.pi / 4)), Tone.slate,
              roughness: 0.4)
        b.cylinder(height: 0.006, radius: 0.008, at: f.point([0, h + 0.013, 0]), rotation: f.rotation(), Tone.charcoal,
                   roughness: 0.4, sides: 10)
        // A handle on its side and the blades in its foot.
        b.box([0.006, 0.06, 0.012], at: f.point([0.044, h * 0.55, 0]), rotation: f.rotation(), Tone.slate, roughness: 0.4)
        for yaw: Float in [0, .pi / 2] {
            b.box([0.03, 0.002, 0.005], at: f.point([0, 0.012, 0]), rotation: f.rotation(.y(yaw)), Tone.steel,
                  roughness: 0.2)
        }
    }

    // MARK: Furniture

    static let islandSize = SIMD3<Float>(0.56, 0.1, 0.24)

    /// The low island she watches from beside: the board, the hob and the oven's place are on it.
    private static func island(_ b: inout MeshBatch, _ f: KitchenFrame) {
        let s = islandSize
        b.box([s.x, 0.014, s.z], at: f.point([0, s.y - 0.007, 0]), rotation: f.rotation(), Tone.wood, roughness: 0.6)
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
        b.cylinder(height: 0.002, radius: 0.084, at: f.point([0, 0.131, 0]), rotation: f.rotation(), 0xF3E6D2,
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
        let jars: [(Float, UInt32, Float)] = [(-0.11, 0xE9C9A0, 0.05), (-0.07, 0xF2A65E, 0.04), (-0.03, 0xA9C27E, 0.056)]
        for (x, tone, height) in jars {
            b.cylinder(height: height, radius: 0.016, at: f.point([x, 0.005 + height / 2, 0.032]), rotation: f.rotation(),
                       tone, roughness: 0.3)
            b.cylinder(height: 0.008, radius: 0.017, at: f.point([x, 0.009 + height, 0.032]), rotation: f.rotation(),
                       0xC96F4A, roughness: 0.6)
        }
        for i in 0..<4 {
            plate(&b, f.moved([0.07, 0.005 + Float(i) * 0.0075, 0.03]))
        }
        for i in 0..<3 {
            let x = -0.09 + Float(i) * 0.06
            b.lathe([[0, 0], [0.02, 0], [0.026, 0.022], [0.022, 0.022], [0.016, 0.004], [0, 0.004]],
                    at: f.point([x, 0.095, 0.03]), rotation: f.rotation(), [Tone.cream, Tone.coral, Tone.sage][i],
                    roughness: 0.4, sides: 18)
        }
    }
}

/// What a kitchen prop is, for the contact sheets and the scene's placements.
enum KitchenProp: Hashable, CaseIterable {
    case tool(KitchenTool)
    case appliance(Appliance)
    case island, table, chair, stool, shelf

    static var allCases: [KitchenProp] {
        KitchenTool.allCases.map(KitchenProp.tool) + Appliance.allCases.map(KitchenProp.appliance)
            + [.island, .table, .chair, .stool, .shelf]
    }

    var title: String {
        switch self {
        case .tool(let tool): tool.rawValue.capitalized
        case .appliance(let appliance): appliance.title
        case .island: "Island"
        case .table: "Table"
        case .chair: "Chair"
        case .stool: "Stool"
        case .shelf: "Shelf"
        }
    }
}
