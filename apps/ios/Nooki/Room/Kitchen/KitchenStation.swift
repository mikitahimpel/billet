import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

/// One step of a recipe played in the kitchen corner: it builds its props under the stage's root, answers touches,
/// and hands back how the step went once, from `update`. The cook stage plays them one after another.
@MainActor
protocol KitchenStation: AnyObject {
    /// In the pivot's space.
    var focus: [SIMD3<Float>] { get }
    var cue: GameCue? { get }
    var action: String? { get }
    var assist: String? { get }
    func began(_ touch: GameTouch)
    func moved(_ touch: GameTouch)
    func ended(_ touch: GameTouch?)
    /// The step's result, the one frame it ends.
    func update(_ dt: Float) -> StepResult?
    func act()
    func assistAct()
    func remove()
}

extension KitchenStation {
    var action: String? { nil }
    var assist: String? { nil }
    func moved(_ touch: GameTouch) {}
    func ended(_ touch: GameTouch?) {}
    func act() {}
    func assistAct() {}
}

/// Where the kitchen's stations stand, in the pivot's space.
enum KitchenPlaces {
    static var islandTop: Float { CookingKitchen.lift([0, CookingKitchenLayout.islandTop, 0]).y }
    static var board: SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.board.point([0, KitchenProps.boardTop, 0]))
    }
    /// The hob's right ring, the one the static pan leaves free.
    static var ring: SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.hob.point(KitchenProps.hobRings[1]))
    }
    static func appliance(_ appliance: Appliance) -> SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.spot(appliance).point(.zero))
    }
}

extension Entity {
    /// A model of clay geometry built by `build` in its own frame, as a child at `position`.
    @discardableResult
    func kitchenModel(at position: SIMD3<Float> = .zero, scale: Float = 1,
                      _ build: (inout MeshBatch, KitchenFrame) -> Void) -> Entity {
        let model = Entity()
        var batch = MeshBatch()
        build(&batch, KitchenFrame(at: .zero))
        batch.commit(into: model)
        model.position = position
        model.scale = .init(repeating: scale)
        addChild(model)
        return model
    }

    @discardableResult
    func food(_ food: Food, _ state: FoodState, at position: SIMD3<Float>, scale: Float = 1) -> Entity {
        kitchenModel(at: position, scale: scale) { b, f in KitchenFoodMesh.add(food, state, to: &b, in: f) }
    }
}

/// The angle of a touch round a point on a level plane, for drawing circles, and how fast it goes round.
struct Circling {
    /// The shortest time a pace is read over, so two reads in one instant do not divide by nothing.
    private static let shortest: TimeInterval = 1.0 / 120
    let center: SIMD3<Float>
    private var last: Float?
    /// Turns swept since the pace was last read, and when that was.
    private var unread = 0.0
    private var readAt = ProcessInfo.processInfo.systemUptime

    init(center: SIMD3<Float>) { self.center = center }

    /// Turns swept since the last touch, either way.
    mutating func turns(_ touch: GameTouch) -> Double {
        guard let point = touch.onPlane(y: center.y) else { return 0 }
        let angle = atan2(point.z - center.z, point.x - center.x)
        defer { last = angle }
        guard let last else { return 0 }
        var delta = angle - last
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        let turns = Double(abs(delta) / (2 * .pi))
        unread += turns
        return turns
    }

    /// Turns a second since the last read, by the clock: frames and touches do not arrive evenly, and a frame's own
    /// time is capped, so neither can be trusted to measure the finger.
    mutating func pace() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        let pace = unread / max(now - readAt, Self.shortest)
        unread = 0
        readAt = now
        return pace
    }

    mutating func lift() { last = nil }

    var angle: Float? { last }
}

// MARK: - Chop

/// Chop: the knife sweeps over the food on the board; a tap brings it down (`ChopMachine`).
@MainActor
final class ChopStation: KitchenStation {
    private static let span: Float = 0.09
    private static let pieces = 4
    private let deck: GameDeck
    private let root: Entity
    private let food: Food
    private var state = ChopMachine.start(pieces: ChopStation.pieces)
    private var foodModel: Entity
    private let knife: Entity
    private var marks: [Entity] = []
    private var drop: Float = 0
    private var result: StepResult?
    private var reported = false
    private let center = KitchenPlaces.board

    init(food: Food, under parent: Entity, deck: GameDeck) {
        self.food = food
        self.deck = deck
        root = parent.group()
        foodModel = root.food(food, .raw, at: center)
        knife = root.kitchenModel(at: center + [0, 0.07, 0]) { b, f in KitchenProps.add(.knife, to: &b, in: f.tilted(.y(.pi / 2) * .z(.pi / 2))) }
        guard case .chopping(let board) = state else { return }
        for line in board.lines {
            let x = center.x + (Float(line) - 0.5) * Self.span
            let mark = root.kitchenModel(at: [x, center.y + 0.034, center.z]) { b, f in
                for z: Float in [-0.016, 0, 0.016] {
                    b.box([0.0015, 0.0015, 0.008], at: f.point([0, 0, z]), 0x5B3A28, roughness: 0.9)
                }
            }
            marks.append(mark)
        }
        deck.say("Tap as the knife crosses each line")
    }

    var focus: [SIMD3<Float>] {
        [center + [-0.08, 0, 0.03], center + [0.08, 0, 0.03], center + [0, 0.1, 0]]
    }

    var cue: GameCue? {
        guard case .chopping(let board) = state, board.cuts.isEmpty, board.misses == 0 else { return nil }
        return GameCue(step: 10, gesture: .tap, at: knife.position)
    }

    func began(_ touch: GameTouch) {
        let (next, outputs) = ChopMachine.transition(state, .tap)
        state = next
        drop = 1
        for output in outputs {
            switch output {
            case .cut(let line, let score):
                marks[line].isEnabled = false
                deck.tap(score >= 80 ? 0.8 : 0.5)
                if score >= 90 { deck.cheer() }
            case .missed:
                deck.thump()
                deck.say("Wait for the knife to reach a line", for: 2)
            case .finished(let done):
                result = done
                foodModel.removeFromParent()
                foodModel = root.food(food, .chopped, at: center)
            }
        }
    }

    func update(_ dt: Float) -> StepResult? {
        let (next, _) = ChopMachine.transition(state, .tick(Double(dt)))
        state = next
        drop = max(drop - dt * 5, 0)
        if case .chopping(let board) = state {
            let x = center.x + (Float(board.knife) - 0.5) * Self.span
            knife.position = [x, center.y + 0.04 + 0.03 * (1 - drop), center.z]
            deck.show(Double(board.cuts.count) / Double(board.lines.count), "Cuts")
        }
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}

// MARK: - Whisk and stir

/// Whisk in a bowl on the board, or stir a pot on the hob (`PaceMachine`): circles drawn round the middle.
@MainActor
final class PaceStation: KitchenStation {
    private let deck: GameDeck
    private let root: Entity
    private let kind: PaceMachine.Kind
    private let foods: [Food]
    private var state: PaceMachine.State
    private var circling: Circling
    private let tool: Entity
    private var contents: Entity
    private var steam: [Entity] = []
    private var clock: Float = 0
    private var result: StepResult?
    private var reported = false
    private var touched = false

    init(kind: PaceMachine.Kind, foods: [Food], under parent: Entity, deck: GameDeck) {
        self.kind = kind
        self.foods = foods
        self.deck = deck
        state = PaceMachine.start(kind)
        root = parent.group()
        let center: SIMD3<Float>
        switch kind {
        case .whisk:
            center = KitchenPlaces.board
            root.kitchenModel(at: center) { b, f in KitchenProps.add(.bowl, to: &b, in: f) }
            contents = root.food(foods.first ?? .batter, .raw, at: center + [0, 0.002, 0], scale: foods.first == .batter ? 1 : 0.7)
            tool = root.kitchenModel(at: center + [0, 0.006, 0]) { b, f in KitchenProps.add(.whisk, to: &b, in: f) }
            deck.say("Draw circles in the bowl, steady, in the green")
        case .stir:
            center = KitchenPlaces.ring + [0, 0.012, 0]
            root.kitchenModel(at: center) { b, f in KitchenProps.add(.pot, to: &b, in: f) }
            contents = Entity()
            root.addChild(contents)
            for (i, food) in foods.enumerated() {
                let a = Float(i) * 2.1
                contents.food(food, .chopped, at: center + [cos(a) * 0.012, 0.03, sin(a) * 0.012], scale: 0.55)
            }
            tool = root.kitchenModel(at: center + [0, 0.02, 0]) { b, f in
                b.cylinder(height: 0.09, radius: 0.003, at: f.point([0, 0.05, 0]), rotation: f.rotation(.z(0.3)),
                           KitchenTone.woodDark, roughness: 0.6, sides: 8)
                b.sphere(radius: 0.008, at: f.point([0.012, 0.008, 0]), scale: [1, 0.5, 1.3], KitchenTone.wood)
            }
            for i in 0..<3 {
                let puff = root.kitchenModel(at: center + [Float(i - 1) * 0.015, 0.07, 0]) { b, f in
                    b.sphere(radius: 0.008, at: f.point(.zero), 0xFFFFFF, roughness: 1)
                }
                puff.isEnabled = false
                steam.append(puff)
            }
            deck.say("Stir to keep the pot simmering")
        }
        circling = Circling(center: center)
    }

    private var center: SIMD3<Float> { circling.center }

    var focus: [SIMD3<Float>] {
        [center + [-0.07, 0, 0.04], center + [0.07, 0, 0.04], center + [0, 0.11, 0]]
    }

    var cue: GameCue? {
        guard !touched else { return nil }
        return GameCue(step: 20, gesture: .drag(to: center + [0.03, 0, 0.03]), at: center + [-0.03, 0, -0.01])
    }

    func began(_ touch: GameTouch) {
        touched = true
        circling.lift()
        _ = circling.turns(touch)
    }

    func moved(_ touch: GameTouch) {
        let turns = circling.turns(touch)
        if turns > 0.02 { deck.stroke() }
    }

    func ended(_ touch: GameTouch?) { circling.lift() }

    func update(_ dt: Float) -> StepResult? {
        clock += dt
        // The frame's share of the steady pace, so the machine reads the same pace whatever the frame rate.
        state = PaceMachine.transition(state, .turned(circling.pace() * Double(dt))).0
        let (next, outputs) = PaceMachine.transition(state, .tick(Double(dt)))
        state = next
        for output in outputs {
            switch output {
            case .splashed:
                deck.thump()
                deck.say("Gently! A little slower", for: 2)
            case .finished(let done):
                result = done
                if kind == .whisk, let first = foods.first {
                    contents.removeFromParent()
                    contents = root.food(first, .chopped, at: center + [0, 0.002, 0], scale: first == .batter ? 1 : 0.7)
                }
                if done.burnt { deck.say("It caught on the bottom", for: 3) }
            }
        }
        if let angle = circling.angle {
            tool.position = center + [cos(angle) * 0.018, kind == .whisk ? 0.006 : 0.02, sin(angle) * 0.018]
        }
        if case .going(let bowl) = state {
            let label: String
            if kind == .stir, bowl.heat > 0.75 {
                label = "Too hot, stir!"
            } else {
                label = bowl.inBand ? "Just right" : (bowl.pace < 0.9 ? "Faster" : "Slower")
            }
            deck.show(bowl.progress, label)
            for (i, puff) in steam.enumerated() {
                puff.isEnabled = bowl.heat > 0.6
                let rise = (clock * 0.6 + Float(i) * 0.33).truncatingRemainder(dividingBy: 1)
                puff.position.y = center.y + 0.05 + rise * 0.06
            }
        }
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}
