import AppKit
import KitchenInterface
import Metal
import SceneKit
import simd

// Renders every kitchen prop, every food in each state and every plated dish from the app's own builders into
// contact sheets: kitchen-props <out-dir> [--tile 360]. Each subject is lit by one warm key light and a soft fill on
// a warm ground that catches its shadow, from the three-quarter view a player sees the counter from.

struct Subject {
    let title: String
    let build: (inout MeshBatch) -> Void
    /// A fixed camera (eye, target, field of view) instead of one framed on the subject's bounds.
    var camera: (eye: SIMD3<Float>, target: SIMD3<Float>, fov: CGFloat)? = nil
}

struct Sheet {
    let name: String
    let columns: Int
    let rowTitles: [String]?
    let columnTitles: [String]?
    let subjects: [Subject]
}

let arguments = CommandLine.arguments.dropFirst()
guard let outPath = arguments.first else {
    FileHandle.standardError.write("usage: kitchen-props <out-dir> [--tile <px>]\n".data(using: .utf8)!)
    exit(2)
}
let tile: Int = arguments.firstIndex(of: "--tile").flatMap { Int(arguments[arguments.index(after: $0)]) } ?? 360
let out = URL(fileURLWithPath: outPath, isDirectory: true)
try FileManager.default.createDirectory(at: out.appending(path: "tiles"), withIntermediateDirectories: true)

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

/// The batch as SceneKit nodes, one per material, and its bounds.
func node(of batch: MeshBatch) -> (SCNNode, min: SIMD3<Float>, max: SIMD3<Float>) {
    let root = SCNNode()
    var low = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
    var high = -low
    batch.forEachMesh { hex, roughness, positions, normals, indices in
        for p in positions {
            low = simd_min(low, p)
            high = simd_max(high, p)
        }
        let vertices = SCNGeometrySource(vertices: positions.map { SCNVector3($0.x, $0.y, $0.z) })
        let normalSource = SCNGeometrySource(normals: normals.map { SCNVector3($0.x, $0.y, $0.z) })
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vertices, normalSource], elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color(hex)
        material.roughness.contents = NSNumber(value: roughness)
        material.metalness.contents = NSNumber(value: 0)
        geometry.materials = [material]
        root.addChildNode(SCNNode(geometry: geometry))
    }
    return (root, low, high)
}

let device = MTLCreateSystemDefaultDevice()
let renderer = SCNRenderer(device: device, options: nil)

/// The view direction: from the front, a little to the left and above, as the game's camera looks at the counter.
let viewDirection = simd_normalize(SIMD3<Float>(-0.35, 0.62, 1))

func render(_ subject: Subject, size: Int, height: Int? = nil, direction: SIMD3<Float> = viewDirection,
            fov fitted: CGFloat = 22, clear: Bool = false) -> CGImage? {
    let fov = subject.camera?.fov ?? fitted
    var batch = MeshBatch()
    subject.build(&batch)
    let (model, low, high) = node(of: batch)
    let scene = SCNScene()
    scene.background.contents = clear ? NSColor.clear : color(0xF3E9DA)
    scene.rootNode.addChildNode(model)

    let ground = SCNNode(geometry: SCNFloor())
    ground.geometry?.firstMaterial?.lightingModel = .shadowOnly
    ground.position = SCNVector3(0, CGFloat(low.y) - 0.0002, 0)
    (ground.geometry as? SCNFloor)?.reflectivity = 0
    scene.rootNode.addChildNode(ground)

    let center = (low + high) / 2
    let radius = max(simd_length(high - low) / 2, 0.01)
    let distance = radius / Float(sin(fov / 2 * .pi / 180)) * 1.08
    let camera = SCNNode()
    camera.camera = SCNCamera()
    camera.camera?.fieldOfView = fov
    camera.camera?.zNear = Double(distance * 0.05)
    camera.camera?.zFar = Double(distance * 4)
    if let fixed = subject.camera {
        camera.camera?.zNear = 0.3
        camera.camera?.zFar = 8
        camera.simdPosition = fixed.eye
        camera.simdLook(at: fixed.target)
    } else {
        camera.simdPosition = center + direction * distance
        camera.simdLook(at: center)
    }
    scene.rootNode.addChildNode(camera)

    let key = SCNNode()
    key.light = SCNLight()
    key.light?.type = .directional
    key.light?.color = color(0xFFF0D8)
    key.light?.intensity = 1150
    key.light?.castsShadow = true
    key.light?.shadowMode = .deferred
    key.light?.shadowColor = NSColor(white: 0.28, alpha: 0.42)
    key.light?.shadowRadius = 6
    key.light?.shadowSampleCount = 16
    key.light?.orthographicScale = CGFloat(radius * 3)
    key.simdPosition = center + SIMD3<Float>(-0.6, 1.5, 0.8) * radius * 4
    key.simdLook(at: center)
    scene.rootNode.addChildNode(key)

    let fill = SCNNode()
    fill.light = SCNLight()
    fill.light?.type = .directional
    fill.light?.color = color(0xFFE2C4)
    fill.light?.intensity = 380
    fill.simdPosition = center + SIMD3<Float>(1.5, 1.2, 1.6)
    fill.simdLook(at: center)
    scene.rootNode.addChildNode(fill)

    let ambient = SCNNode()
    ambient.light = SCNLight()
    ambient.light?.type = .ambient
    ambient.light?.color = color(0xFFE7C4)
    ambient.light?.intensity = 420
    scene.rootNode.addChildNode(ambient)

    renderer.scene = scene
    renderer.pointOfView = camera
    let frame = CGSize(width: size, height: height ?? size)
    let image = renderer.snapshot(atTime: 0, with: frame, antialiasingMode: .multisampling4X)
    return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
}

func write(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
}

func slug(_ text: String) -> String {
    text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { $0.append($1) }
}

func sheet(_ sheet: Sheet) {
    let label: CGFloat = 34
    let margin: CGFloat = sheet.rowTitles == nil ? 0 : 150
    let header: CGFloat = sheet.columnTitles == nil ? 0 : 40
    let rows = (sheet.subjects.count + sheet.columns - 1) / sheet.columns
    let cell = CGSize(width: CGFloat(tile), height: CGFloat(tile) + (sheet.rowTitles == nil ? label : 0))
    let size = CGSize(width: margin + cell.width * CGFloat(sheet.columns), height: header + cell.height * CGFloat(rows))
    let canvas = NSImage(size: size)
    canvas.lockFocus()
    color(0xFBF5EA).setFill()
    NSRect(origin: .zero, size: size).fill()
    let titleFont = NSFont.systemFont(ofSize: 17, weight: .semibold)
    let textColor = color(0x5B3A28)
    func draw(_ text: String, in rect: NSRect, align: NSTextAlignment = .center) {
        let style = NSMutableParagraphStyle()
        style.alignment = align
        (text as NSString).draw(in: rect, withAttributes: [.font: titleFont, .foregroundColor: textColor,
                                                           .paragraphStyle: style])
    }
    for (index, subject) in sheet.subjects.enumerated() {
        let column = index % sheet.columns
        let row = index / sheet.columns
        guard let image = render(subject, size: tile) else { continue }
        write(image, to: out.appending(path: "tiles/\(sheet.name)-\(slug(subject.title)).png"))
        let x = margin + CGFloat(column) * cell.width
        let top = size.height - header - CGFloat(row) * cell.height
        let picture = NSRect(x: x, y: top - CGFloat(tile), width: CGFloat(tile), height: CGFloat(tile))
        NSImage(cgImage: image, size: picture.size).draw(in: picture)
        if sheet.rowTitles == nil {
            draw(subject.title, in: NSRect(x: x, y: top - cell.height + 6, width: cell.width, height: label - 8))
        }
    }
    if let titles = sheet.columnTitles {
        for (column, title) in titles.enumerated() {
            draw(title, in: NSRect(x: margin + CGFloat(column) * cell.width, y: size.height - header + 8,
                                   width: cell.width, height: header - 12))
        }
    }
    if let titles = sheet.rowTitles {
        for (row, title) in titles.enumerated() {
            let top = size.height - header - CGFloat(row) * cell.height
            draw(title, in: NSRect(x: 12, y: top - cell.height / 2 - 12, width: margin - 16, height: 26), align: .left)
        }
    }
    canvas.unlockFocus()
    if let cg = canvas.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        write(cg, to: out.appending(path: "\(sheet.name).png"))
    }
    print("\(sheet.name).png: \(sheet.subjects.count) subjects")
}

let origin = KitchenFrame(at: .zero)

let props = Sheet(name: "props", columns: 5, rowTitles: nil, columnTitles: nil, subjects: KitchenProp.allCases.map { prop in
    Subject(title: prop.title) { KitchenProps.add(prop, to: &$0, in: origin) }
})

let foods = Sheet(
    name: "foods", columns: FoodState.allCases.count, rowTitles: Food.allCases.map(\.title),
    columnTitles: FoodState.allCases.map { $0.rawValue.capitalized },
    subjects: Food.allCases.flatMap { food in
        FoodState.allCases.map { state in
            Subject(title: "\(food.rawValue) \(state.rawValue)") { KitchenFoodMesh.add(food, state, to: &$0, in: origin) }
        }
    })

let dishes = Sheet(
    name: "dishes", columns: 5, rowTitles: nil, columnTitles: nil,
    subjects: Recipe.allCases.map { recipe in
        let garnish = Garnish.allCases[recipe.rawValue % Garnish.allCases.count]
        let dish = Dish(recipe: recipe, stars: 3, burnt: false, garnish: garnish)
        return Subject(title: recipe.title) { KitchenFoodMesh.dish(dish, to: &$0, in: origin) }
    })

/// Only a recipe with a heat step can burn.
let burntDishes = Sheet(
    name: "dishes-burnt", columns: 5, rowTitles: nil, columnTitles: nil,
    subjects: Recipe.allCases.filter { $0.steps.contains { $0.technique.heats } }.map { recipe in
        let dish = Dish(recipe: recipe, stars: 1, burnt: true, garnish: .none)
        return Subject(title: "\(recipe.title), burnt") { KitchenFoodMesh.dish(dish, to: &$0, in: origin) }
    })

/// The walls the app paints with a fade (`fadedWall`), as plain boxes here.
func walls(_ b: inout MeshBatch) {
    let back = CookingKitchenLayout.backZ
    b.box([1.8, 1.4, 0.02], at: [0, 0.7, back - 0.01], 0xEFDCC2, roughness: 0.9)
    b.box([0.02, 1.4, 1.6], at: [-0.9, 0.7, 0.3], 0xE6CFB0, roughness: 0.9)
}

/// The game's camera (`TabletopRoom.framing`) for the whole kitchen, and a closer one over the island.
let wide = (eye: SIMD3<Float>(0, 0.07, 0.02) + simd_normalize(SIMD3<Float>(0.1, 0.24, 1)) * 3.2,
            target: SIMD3<Float>(0, 0.07, 0.02), fov: CGFloat(26))
let island = (eye: SIMD3<Float>(0, 0.1, -0.06) + simd_normalize(SIMD3<Float>(0.05, 0.6, 1)) * 2.2,
              target: SIMD3<Float>(0, 0.1, -0.06), fov: CGFloat(16))

let kitchen = Sheet(
    name: "kitchen", columns: 2, rowTitles: nil, columnTitles: nil,
    subjects: [
        Subject(title: "A new kitchen: nothing bought", build: { b in
            walls(&b)
            CookingKitchenLayout.build(into: &b, owned: [])
        }, camera: wide),
        Subject(title: "Every appliance bought", build: { b in
            walls(&b)
            CookingKitchenLayout.build(into: &b, owned: Set(Appliance.allCases))
        }, camera: wide),
        Subject(title: "The island, where steps are played", build: { b in
            walls(&b)
            CookingKitchenLayout.build(into: &b, owned: Set(Appliance.allCases))
        }, camera: island),
        Subject(title: "A dish waiting under the cloche", build: { b in
            walls(&b)
            CookingKitchenLayout.build(into: &b, owned: [.stove])
            KitchenProps.add(.tool(.cloche), to: &b, in: CookingKitchenLayout.cloche)
            KitchenFoodMesh.dish(Dish(recipe: .pancakes, stars: 3, burnt: false, garnish: .heart), to: &b,
                                 in: CookingKitchenLayout.cloche.moved([0.0, 0, 0.1]))
        }, camera: (eye: SIMD3<Float>(-0.4, 0.13, 0.02) + simd_normalize(SIMD3<Float>(0.1, 0.5, 1)) * 1.6,
                    target: SIMD3<Float>(-0.4, 0.13, 0.04), fov: 16)),
    ])

var counts: [(String, Int)] = []
for prop in KitchenProp.allCases {
    var batch = MeshBatch()
    KitchenProps.add(prop, to: &batch, in: origin)
    counts.append((prop.title, batch.triangleCount))
}
print(counts.map { "\($0.0): \($0.1) tris" }.joined(separator: ", "))

let only = Set(arguments.dropFirst().filter { !$0.hasPrefix("--") && Int($0) == nil })

/// The app's pictures of each appliance and each dish (`Kitchen_<id>.png`, transparent), for the Shop's cards and
/// the recipe book; `run.sh` turns them into WebP.
if only.contains("icons") {
    let icons = out.appending(path: "icons")
    try FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
    var subjects: [(String, Subject)] = Appliance.allCases.map { appliance in
        (appliance.rawValue, Subject(title: appliance.title) { KitchenProps.add(.appliance(appliance), to: &$0, in: origin) })
    }
    subjects += Recipe.allCases.map { recipe in
        let dish = Dish(recipe: recipe, stars: 3, burnt: false, garnish: .none)
        return ("dish-\(recipe.rawValue)", Subject(title: recipe.title) { KitchenFoodMesh.dish(dish, to: &$0, in: origin) })
    }
    for (id, subject) in subjects {
        guard let image = render(subject, size: tile, clear: true) else { continue }
        write(image, to: icons.appending(path: "Kitchen_\(id).png"))
    }
    print("icons: \(subjects.count)")
}
for each in [props, foods, dishes, burntDishes, kitchen] where only.isEmpty || only.contains(each.name) {
    sheet(each)
}
