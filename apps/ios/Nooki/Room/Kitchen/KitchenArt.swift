import KitchenInterface
import RealityKit
import UIKit

/// One of the kitchen's baked models (`Resources/Kitchen/Kitchen_<file>.usdz`, made by tools/kitchen-art): a food with
/// every look it has, a dish, a tool or an appliance. Each is in room metres, its base's middle at the origin, its
/// front toward +z, and holds its looks and moving parts as named parts.
enum KitchenAsset: Hashable {
    case food(Food)
    case dish(Recipe)
    case tool(KitchenArtTool)
    case appliance(Appliance)
    case garnish

    var file: String {
        switch self {
        case .food(let food): "Kitchen_food-\(food.rawValue)"
        case .dish(let recipe): "Kitchen_dish-\(recipe.key)"
        case .tool(let tool): "Kitchen_tool-\(tool.rawValue)"
        case .appliance(let appliance): "Kitchen_appliance-\(appliance.rawValue)"
        case .garnish: "Kitchen_garnish"
        }
    }

    /// A part's entity name: the bake names each part `<file without Kitchen_, - as _>_<part>`.
    func prim(_ part: String) -> String {
        String(file.dropFirst("Kitchen_".count)).replacingOccurrences(of: "-", with: "_") + "_" + part
    }

    /// Every model a recipe's steps and its dish use, loaded before its first step.
    static func needed(by recipe: Recipe) -> [KitchenAsset] {
        var foods = Set(recipe.steps.flatMap(\.foods))
        foods.insert(.bread)
        let tools: [KitchenAsset] = KitchenArtTool.allCases.map { .tool($0) }
        return foods.map { .food($0) } + tools + Appliance.allCases.map { .appliance($0) } + [.dish(recipe), .garnish]
    }
}

/// The tools the kitchen draws, a few more than `KitchenTool` (the spoon the pot is stirred with, the sprinkle jar).
enum KitchenArtTool: String, CaseIterable {
    case board, knife, bowl, whisk, plate, glass, pan, pot, spoon, spatula, cloche, tray, shaker
}

private extension Recipe {
    /// The bake's file names use the recipe's case name, which is stable as the raw value is.
    var key: String {
        switch self {
        case .salad: "salad"
        case .fruitCup: "fruitCup"
        case .sandwich: "sandwich"
        case .pancakes: "pancakes"
        case .eggOnToast: "eggOnToast"
        case .soup: "soup"
        case .cookies: "cookies"
        case .fishAndPotatoes: "fishAndPotatoes"
        case .cake: "cake"
        case .smoothie: "smoothie"
        }
    }
}

/// The loaded models, shared by every kitchen scene: a model is read once and its parts cloned. A part asked for before
/// its model has loaded arrives in its holder when it does, so a scene can be built at once.
@MainActor
enum KitchenArt {
    private static var templates: [String: Entity] = [:]
    private static var loading: Set<String> = []
    private static var waiting: [String: [(holder: Entity, part: String)]] = [:]
    private static var ready: [(assets: [KitchenAsset], done: () -> Void)] = []

    static func isLoaded(_ assets: [KitchenAsset]) -> Bool {
        assets.allSatisfy { templates[$0.file] != nil }
    }

    /// Starts loading what is not loaded yet; `done` runs once all of `assets` are in.
    static func load(_ assets: [KitchenAsset], done: (() -> Void)? = nil) {
        if let done {
            if isLoaded(assets) {
                done()
            } else {
                ready.append((assets, done))
            }
        }
        for asset in assets where templates[asset.file] == nil && loading.insert(asset.file).inserted {
            let file = asset.file
            Task {
                do {
                    let model = try await Entity(named: file, in: .main)
                    KitchenFinish.apply(asset, to: model)
                    arrived(model, file: file)
                } catch {
                    // A missing model leaves its holders empty: the scene stays playable without that prop.
                    print("\(file) failed to load: \(error)")
                    arrived(Entity(), file: file)
                }
            }
        }
    }

    private static func arrived(_ model: Entity, file: String) {
        templates[file] = model
        loading.remove(file)
        for (holder, part) in waiting.removeValue(forKey: file) ?? [] {
            if let clone = clone(file: file, prim: part) { holder.addChild(clone) }
        }
        let due = ready.filter { isLoaded($0.assets) }
        ready.removeAll { isLoaded($0.assets) }
        for entry in due { entry.done() }
    }

    private static func clone(file: String, prim: String) -> Entity? {
        templates[file]?.findEntity(named: prim)?.clone(recursive: true)
    }

    /// One part of a model in a fresh holder at the origin: the holder can be moved, turned and scaled freely while
    /// the part keeps the model's own frame inside it.
    static func part(_ asset: KitchenAsset, _ name: String) -> Entity {
        let holder = Entity()
        holder.name = asset.prim(name)
        if templates[asset.file] != nil {
            if let clone = clone(file: asset.file, prim: asset.prim(name)) { holder.addChild(clone) }
        } else {
            waiting[asset.file, default: []].append((holder, asset.prim(name)))
            load([asset])
        }
        return holder
    }

    /// Several parts of one model under one holder.
    static func parts(_ asset: KitchenAsset, _ names: [String]) -> Entity {
        let group = Entity()
        for name in names { group.addChild(part(asset, name)) }
        return group
    }
}

// MARK: - Foods

/// How each food looks in each state, from its model's parts. A cut food's pieces are cut where the knife's lines are,
/// so they lie together as the whole food until they fall; cooking a cut food only browns it (`Browning`).
@MainActor
enum FoodLook {
    /// The knife's foods, whose model holds `piece0` ... `piece3` from left to right.
    static func isCut(_ food: Food) -> Bool {
        switch food {
        case .tomato, .cucumber, .carrot, .potato, .strawberry, .banana, .cheese, .bread: true
        case .egg, .fish, .batter, .dough: false
        }
    }

    static let pieceCount = 4

    static func rawParts(_ food: Food) -> [String] {
        switch food {
        case .tomato, .carrot, .strawberry: ["whole", "top"]
        case .cucumber, .potato, .banana, .cheese, .bread, .egg, .fish: ["whole"]
        case .batter: ["lumpy"]
        case .dough: ["ball"]
        }
    }

    /// The pieces in place, as cut: together they are the raw food.
    static func pieces(_ food: Food) -> [Entity] {
        (0..<pieceCount).map { KitchenArt.part(.food(food), "piece\($0)") }
    }

    static func make(_ food: Food, _ state: FoodState) -> Entity {
        let asset = KitchenAsset.food(food)
        switch state {
        case .raw:
            return KitchenArt.parts(asset, rawParts(food))
        case .chopped:
            return chopped(food)
        case .cooked, .burnt:
            return cooked(food, burnt: state == .burnt)
        case .plated:
            let plate = Entity()
            plate.addChild(KitchenArt.part(.tool(.plate), "plate"))
            let look = onPlate(food)
            let model = look == .chopped ? chopped(food) : cooked(food, burnt: false)
            model.position.y = KitchenSizes.plateFloor
            plate.addChild(model)
            return plate
        }
    }

    /// The look a food has on the plate: cut when it is eaten raw, cooked when it is cooked.
    static func onPlate(_ food: Food) -> FoodState {
        switch food {
        case .tomato, .cucumber, .strawberry, .banana, .cheese, .bread: .chopped
        case .carrot, .potato, .egg, .fish, .batter, .dough: .cooked
        }
    }

    static func chopped(_ food: Food) -> Entity {
        let asset = KitchenAsset.food(food)
        guard isCut(food) else {
            switch food {
            case .egg: return KitchenArt.part(asset, "cracked")
            case .batter: return KitchenArt.part(asset, "smooth")
            case .dough: return KitchenArt.part(asset, "balls")
            case .fish: return KitchenArt.part(asset, "fillet")
            case .tomato, .cucumber, .carrot, .potato, .strawberry, .banana, .cheese, .bread:
                return Entity()
            }
        }
        let group = Entity()
        let pieces = pieces(food)
        for piece in pieces { group.addChild(piece) }
        for (i, piece) in pieces.enumerated() { piece.transform = Fall.rest(of: piece, index: i, count: pieces.count) }
        return group
    }

    static func cooked(_ food: Food, burnt: Bool) -> Entity {
        let asset = KitchenAsset.food(food)
        switch food {
        case .bread: return KitchenArt.part(asset, burnt ? "toastBurnt" : "toast")
        case .egg: return KitchenArt.part(asset, burnt ? "friedBurnt" : "fried")
        case .fish: return KitchenArt.part(asset, burnt ? "filletBurnt" : "fillet")
        case .batter: return KitchenArt.part(asset, burnt ? "pancakeBurnt" : "pancake")
        case .dough: return KitchenArt.part(asset, burnt ? "cookiesBurnt" : "cookies")
        case .tomato, .cucumber, .carrot, .potato, .strawberry, .banana, .cheese:
            let model = chopped(food)
            Browning.apply(burnt ? 1 : Browning.cooked, to: model)
            return model
        }
    }

    /// The pour in the pan and the cake in the oven: batter's looks on the heat.
    static func onHeat(_ food: Food, baking: Bool) -> (raw: Entity, cooked: Entity, burnt: Entity) {
        let asset = KitchenAsset.food(food)
        func looks(_ raw: String, _ cooked: String) -> (raw: Entity, cooked: Entity, burnt: Entity) {
            (KitchenArt.part(asset, raw), KitchenArt.part(asset, cooked), KitchenArt.part(asset, cooked + "Burnt"))
        }
        switch food {
        case .batter where baking: return looks("smooth", "cake")
        case .batter: return looks("pour", "pancake")
        case .egg: return looks("cracked", "fried")
        case .dough: return looks("balls", "cookies")
        case .fish: return looks("whole", "fillet")
        case .tomato, .cucumber, .carrot, .potato, .strawberry, .banana, .cheese, .bread:
            return (chopped(food), cooked(food, burnt: false), cooked(food, burnt: true))
        }
    }
}

/// Where a cut piece comes to rest once it has fallen: on its cut face, the pieces side by side along x round the
/// food's middle, a little apart and staggered as slices land. The left half falls leftward, the right half
/// rightward.
enum Fall {
    /// How much of a laid piece's width the next one covers: a little, so the row of four stays inside the close frame
    /// of the chop, about 9 cm across for a tomato, and each slice still shows its cut face.
    static let overlap: Float = 0.25
    static let stagger: Float = 0.005

    @MainActor
    static func rest(of piece: Entity, index: Int, count: Int) -> Transform {
        let bounds = piece.children.first?.visualBounds(relativeTo: piece) ?? BoundingBox()
        let leftward = index < count / 2
        // A quarter turn about z lays a cut face (normal +x on the left half, -x on the right) face down.
        let turn = simd_quatf(angle: leftward ? -.pi / 2 : .pi / 2, axis: [0, 0, 1])
        let size = bounds.extents
        let width = size.y * (1 - overlap)
        let spread = Float(index) - Float(count - 1) / 2
        let target = SIMD3<Float>(spread * width, size.x / 2, (index % 2 == 0 ? 1 : -1) * stagger)
        return Transform(rotation: turn, translation: target - turn.act(bounds.center))
    }
}

/// The colour cooking gives a food: a warm brown that deepens, then a char. Applied as a tint over the baked colour,
/// so any food browns the same way and the cross-fade to its cooked model starts from the same shade.
@MainActor
enum Browning {
    /// Where a cooked food rests on the scale: browned, not charred.
    static let cooked: Float = 0.55

    static func tint(_ amount: Float) -> UIColor {
        let raw = SIMD3<Float>(1, 1, 1)
        let golden = SIMD3<Float>(0.93, 0.72, 0.5)
        let char = SIMD3<Float>(0.24, 0.17, 0.13)
        let t = min(max(amount, 0), 1)
        let c = t < cooked ? mix(raw, golden, t / cooked) : mix(golden, char, (t - cooked) / (1 - cooked))
        return color(c)
    }

    /// A tint as the room's other tones are written: a hex colour, from 0...1 channels.
    static func color(_ rgb: SIMD3<Float>) -> UIColor {
        let c = simd_clamp(rgb, .zero, .one) * 255
        return UIColor(hex: (UInt32(c.x.rounded()) << 16) | (UInt32(c.y.rounded()) << 8) | UInt32(c.z.rounded()))
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }

    /// 0 raw, `cooked` golden, 1 charred.
    static func apply(_ amount: Float, to entity: Entity) {
        entity.kitchenTint(tint(amount))
    }
}

/// The tint last given to a subtree, in 1/64 steps, so a stage that sets it every frame changes materials only when
/// the colour has moved: a new material is new work for the renderer, and one every frame starves it.
struct KitchenTintStep: Component {
    let step: SIMD3<Int32>
}

extension Entity {
    /// Multiplies every model's base colour under this entity by `color`.
    func kitchenTint(_ color: UIColor) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let step = SIMD3<Int32>(Int32(red * 64), Int32(green * 64), Int32(blue * 64))
        guard components[KitchenTintStep.self]?.step != step else { return }
        components.set(KitchenTintStep(step: step))
        tintModels(color)
    }

    private func tintModels(_ color: UIColor) {
        if var model = components[ModelComponent.self] {
            model.materials = model.materials.map { material in
                guard var pbr = material as? PhysicallyBasedMaterial else { return material }
                pbr.baseColor.tint = color
                return pbr
            }
            components.set(model)
        }
        for child in children { child.tintModels(color) }
    }

    /// Fades the entity and everything under it; a change under a 1/64 step is left out, as for the tint.
    func kitchenOpacity(_ value: Float) {
        let current = components[OpacityComponent.self]?.opacity ?? 1
        guard abs(current - value) >= 1.0 / 64 || (value >= 1) != (current >= 1) else { return }
        components.set(OpacityComponent(opacity: value))
    }

    /// The first descendant whose name ends with `_<part>`: an appliance's moving part inside its model.
    func kitchenPart(_ part: String) -> Entity? {
        if name.hasSuffix("_" + part) { return self }
        for child in children {
            if let found = child.kitchenPart(part) { return found }
        }
        return nil
    }
}

/// Room sizes the stations place things by, in metres, read off the models.
enum KitchenSizes {
    static let boardTop: Float = 0.012
    static let bowlHeight: Float = 0.034
    static let bowlRadius: Float = 0.045
    /// Where food sits on a plate.
    static let plateFloor: Float = 0.003
    static let plateRadius: Float = 0.055
    static let glassHeight: Float = 0.07
    static let panRadius: Float = 0.05
    /// The pan's floor, inside.
    static let panFloor: Float = 0.004
    static let potRadius: Float = 0.04
    static let potHeight: Float = 0.05
    /// The hob's rings, in its frame, and its top.
    static let hobRings: [SIMD3<Float>] = [[-0.045, 0.012, 0], [0.045, 0.012, 0]]
    static let hobSize = SIMD3<Float>(0.21, 0.012, 0.13)
    static let ovenSize = SIMD3<Float>(0.16, 0.136, 0.12)
    /// The oven's rack, in its frame.
    static let ovenRack = SIMD3<Float>(0, 0.037, 0.018)
    static let blenderJarBase: Float = 0.04
    static let blenderJarHeight: Float = 0.1
    /// The mixer's bowl, in its frame.
    static let mixerBowl = SIMD3<Float>(0, 0.018, 0.02)
}

// MARK: - Dishes

/// A served dish: its model, burnt when a heat step burnt it, and its garnish on top.
@MainActor
enum DishLook {
    static func make(_ dish: Dish) -> Entity {
        let asset = KitchenAsset.dish(dish.recipe)
        let group = Entity()
        let canBurn = dish.recipe.steps.contains { $0.technique.heats }
        let model = KitchenArt.part(asset, dish.burnt && canBurn ? "burnt" : "dish")
        group.addChild(model)
        guard let name = garnishPart(dish.garnish) else { return group }
        // The garnish sits on the dish's top, which is known once its model is in.
        KitchenArt.load([asset, .garnish]) { [weak group, weak model] in
            guard let group, let model else { return }
            let top = model.visualBounds(relativeTo: group).max.y
            let garnish = KitchenArt.part(.garnish, name)
            garnish.position = [0.006, top - 0.002, 0.008]
            group.addChild(garnish)
        }
        return group
    }

    private static func garnishPart(_ garnish: Garnish) -> String? {
        switch garnish {
        case .none: nil
        case .herb: "herb"
        case .heart: "heart"
        case .sprinkles: "sprinkles"
        }
    }
}
