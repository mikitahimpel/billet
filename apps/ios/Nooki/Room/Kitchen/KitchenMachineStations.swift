import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

// MARK: - Fry and bake

/// Fry in the pan on the hob (hold to heat, swipe up to flip) or bake in the oven (its Open button), as
/// `HeatMachine` rules. The food shows raw, then cooked once it browns, then burnt.
@MainActor
final class HeatStation: KitchenStation {
    /// Points a finger moves up to count as a flip, not a hold.
    private static let flick: CGFloat = 40
    private let deck: GameDeck
    private let root: Entity
    private let food: Food
    private let baking: Bool
    private let center: SIMD3<Float>
    private var state: HeatMachine.State
    private var model: Entity?
    private var shown: FoodState?
    private var start: CGPoint?
    private var flip: Float = 0
    private var result: StepResult?
    private var reported = false
    private var touched = false

    init(food: Food, baking: Bool, under parent: Entity, deck: GameDeck) {
        self.food = food
        self.baking = baking
        self.deck = deck
        root = parent.group()
        if baking {
            // The tray shows through the oven's window: small, just in front of the glass.
            let oven = KitchenPlaces.appliance(.oven)
            center = oven + [0, 0.006 + KitchenProps.ovenSize.y * 0.38, KitchenProps.ovenSize.z / 2 + 0.012]
            state = HeatMachine.start(.bake)
            deck.say("Open the oven when it turns golden")
        } else {
            center = KitchenPlaces.ring + [0, 0.012, 0]
            root.kitchenModel(at: center) { b, f in KitchenProps.add(.pan, to: &b, in: f) }
            let sides = food == .egg ? 1 : 2
            state = HeatMachine.start(.fry(sides: sides))
            deck.say(sides == 1 ? "Hold to fry, swipe up to serve when golden" : "Hold to fry, swipe up to flip when golden")
        }
        show(.raw)
    }

    private var scale: Float { baking ? 0.42 : 0.85 }

    /// The look for the brown bar: raw until it starts to colour, cooked, then burnt.
    private func show(_ look: FoodState) {
        guard look != shown else { return }
        shown = look
        model?.removeFromParent()
        let at = center + [0, baking ? 0 : 0.004, 0]
        if look == .raw {
            // Raw in the pan: a pour of batter, or the egg cracked into it.
            let rawLook: FoodState = food == .egg || food == .batter ? .chopped : .raw
            if food == .batter {
                model = root.kitchenModel(at: at, scale: scale) { b, f in
                    b.cylinder(height: 0.004, radius: 0.03, at: f.point([0, 0.002, 0]), KitchenFoodMesh.palette(.batter).skin,
                               roughness: 0.4, sides: 22)
                }
            } else {
                model = root.food(food, rawLook, at: at, scale: scale)
            }
        } else {
            model = root.food(food, look, at: at, scale: scale)
        }
    }

    var focus: [SIMD3<Float>] {
        baking
            ? [center + [-0.1, -0.08, 0.02], center + [0.1, -0.08, 0.02], center + [0, 0.1, 0]]
            : [center + [-0.08, 0, 0.04], center + [0.08, 0, 0.04], center + [0, 0.1, 0]]
    }

    var cue: GameCue? {
        guard !baking, !touched else { return nil }
        return GameCue(step: 30, gesture: .hold, at: center)
    }

    var action: String? {
        guard baking, case .cooking = state else { return nil }
        return "Open the oven"
    }

    func act() { turn() }

    func began(_ touch: GameTouch) {
        guard !baking else { return }
        touched = true
        start = touch.point
        state = HeatMachine.transition(state, .held).0
    }

    func moved(_ touch: GameTouch) {
        guard let start, start.y - touch.point.y > Self.flick else { return }
        self.start = nil
        state = HeatMachine.transition(state, .released).0
        turn()
    }

    func ended(_ touch: GameTouch?) {
        start = nil
        state = HeatMachine.transition(state, .released).0
    }

    private func turn() {
        let (next, outputs) = HeatMachine.transition(state, .turned)
        state = next
        handle(outputs)
        flip = 1
    }

    private func handle(_ outputs: [HeatMachine.Output]) {
        for output in outputs {
            switch output {
            case .flipped(let score):
                deck.tap(score >= 80 ? 0.9 : 0.5)
                if score >= 90 { deck.cheer() }
                if case .cooking = state { show(.raw) }
            case .burnt:
                deck.thump()
                deck.say("Oh no, it burnt", for: 3)
                show(.burnt)
            case .finished(let done):
                result = done
                if !done.burnt { show(.cooked) }
            }
        }
    }

    func update(_ dt: Float) -> StepResult? {
        let (next, outputs) = HeatMachine.transition(state, .tick(Double(dt)))
        state = next
        handle(outputs)
        if case .cooking(let pan) = state {
            show(pan.brown >= GoldenWindow.raw * 2 ? .cooked : .raw)
            let label = pan.inWindow ? "Golden!" : (pan.brown > GoldenWindow.end ? "Hurry!" : "Browning")
            deck.show(min(pan.brown, 1), label)
        }
        flip = max(flip - dt * 3, 0)
        model?.position.y = center.y + (baking ? 0 : 0.004) + sin(flip * .pi) * 0.04
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}

// MARK: - Mix

/// The stand mixer: a sideways drag sets its speed lever against the wander (`MixMachine`); the ticket's parts drop
/// into the bowl one by one while the batter is in the band.
@MainActor
final class MixStation: KitchenStation {
    /// Points of sideways drag that move the lever from one end to the other.
    private static let leverWidth: CGFloat = 220
    private let deck: GameDeck
    private let root: Entity
    private let foods: [Food]
    private let bowl: SIMD3<Float>
    private var state: MixMachine.State
    private var dragFrom: (point: CGPoint, lever: Double)?
    private var falling: [(Entity, Float)] = []
    private let batter: Entity
    private var clock: Float = 0
    private var result: StepResult?
    private var reported = false
    private var touched = false

    init(foods: [Food], under parent: Entity, deck: GameDeck) {
        self.foods = foods
        self.deck = deck
        root = parent.group()
        bowl = KitchenPlaces.appliance(.mixer) + [0, 0.014, 0.02]
        state = MixMachine.start(parts: foods.count, seed: UInt64(Date().timeIntervalSince1970))
        batter = root.kitchenModel(at: bowl + [0, 0.03, 0]) { b, f in
            b.cylinder(height: 0.003, radius: 0.03, at: f.point(.zero), KitchenFoodMesh.palette(.batter).skin, roughness: 0.4,
                       sides: 20)
        }
        deck.say("Slide to hold the speed in the green: " + foods.map(\.title).joined(separator: ", then "))
    }

    var focus: [SIMD3<Float>] {
        [bowl + [-0.09, -0.02, 0.04], bowl + [0.09, -0.02, 0.04], bowl + [0, 0.12, 0]]
    }

    var cue: GameCue? {
        guard !touched else { return nil }
        return GameCue(step: 40, gesture: .drag(to: bowl + [0.06, 0, 0.04]), at: bowl + [-0.04, 0, 0.04])
    }

    func began(_ touch: GameTouch) {
        touched = true
        guard case .mixing(let mixer) = state else { return }
        dragFrom = (touch.point, mixer.lever)
    }

    func moved(_ touch: GameTouch) {
        guard let dragFrom else { return }
        let lever = dragFrom.lever + Double((touch.point.x - dragFrom.point.x) / Self.leverWidth)
        state = MixMachine.transition(state, .lever(lever)).0
    }

    func ended(_ touch: GameTouch?) { dragFrom = nil }

    func update(_ dt: Float) -> StepResult? {
        clock += dt
        let (next, outputs) = MixMachine.transition(state, .tick(Double(dt)))
        state = next
        for output in outputs {
            switch output {
            case .added(let index):
                guard foods.indices.contains(index) else { continue }
                let part = root.food(foods[index], .chopped, at: bowl + [0, 0.16, 0], scale: 0.5)
                falling.append((part, 0))
                deck.tap(0.6)
            case .finished(let done):
                result = done
                deck.cheer()
            }
        }
        falling = falling.compactMap { part, time in
            let t = time + dt
            guard t < 0.6 else {
                part.removeFromParent()
                return nil
            }
            part.position.y = bowl.y + 0.16 - 0.13 * min(t / 0.5, 1) * min(t / 0.5, 1)
            return (part, t)
        }
        if case .mixing(let mixer) = state {
            let label = mixer.inBand ? "Just right" : (mixer.speed < 0.5 ? "Faster" : "Slower")
            deck.show(mixer.progress, label, detail: mixer.inBand ? nil : "Speed")
            let wobble = Float(mixer.speed) * 0.004
            batter.position.y = bowl.y + 0.03 + sin(clock * 30) * wobble
        }
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}

// MARK: - Blend

/// The blender: each tap is a pulse (`BlendMachine`). The chunks in the jar shrink; tapping too fast lifts the lid.
@MainActor
final class BlendStation: KitchenStation {
    private let deck: GameDeck
    private let root: Entity
    private let jar: SIMD3<Float>
    private var state = BlendMachine.start
    private let chunks: Entity
    private var smooth: Entity?
    private var shake: Float = 0
    private var splashes: [(Entity, SIMD3<Float>, Float)] = []
    private var result: StepResult?
    private var reported = false
    private var touched = false

    init(foods: [Food], under parent: Entity, deck: GameDeck) {
        self.deck = deck
        root = parent.group()
        jar = KitchenPlaces.appliance(.blender) + [0, KitchenProps.blenderJarBase + 0.012, 0]
        chunks = Entity()
        root.addChild(chunks)
        for (i, food) in foods.enumerated() {
            chunks.food(food, .chopped, at: jar + [Float(i) * 0.008 - 0.004, Float(i) * 0.014, 0], scale: 0.6)
        }
        deck.say("Tap to pulse, steady, so the lid stays on")
    }

    var focus: [SIMD3<Float>] {
        [jar + [-0.08, -0.05, 0.04], jar + [0.08, -0.05, 0.04], jar + [0, 0.12, 0]]
    }

    var cue: GameCue? {
        guard !touched else { return nil }
        return GameCue(step: 50, gesture: .tap, at: jar + [0, 0.05, 0])
    }

    func began(_ touch: GameTouch) {
        touched = true
        let (next, outputs) = BlendMachine.transition(state, .pulse)
        state = next
        shake = 1
        for output in outputs {
            switch output {
            case .pulsed:
                deck.tap(0.5)
            case .spilled:
                deck.thump()
                deck.say("Whoa, the lid lifted. Slower", for: 2)
                for i in 0..<6 {
                    let a = Float(i) / 6 * 2 * .pi
                    let drop = root.kitchenModel(at: jar + [0, KitchenProps.blenderJarHeight, 0]) { b, f in
                        b.sphere(radius: 0.004, at: f.point(.zero), 0xF29AA8, roughness: 0.3)
                    }
                    splashes.append((drop, [cos(a) * 0.12, 0.25, sin(a) * 0.12], 0))
                }
            case .finished(let done):
                result = done
                chunks.isEnabled = false
                smooth = root.kitchenModel(at: jar) { b, f in
                    b.lathe([[0, 0], [0.027, 0], [0.031, 0.06], [0, 0.06]], at: f.point(.zero), 0xF29AA8, roughness: 0.3,
                            sides: 4)
                }
                deck.cheer()
            }
        }
    }

    func update(_ dt: Float) -> StepResult? {
        state = BlendMachine.transition(state, .tick(Double(dt))).0
        shake = max(shake - dt * 4, 0)
        if case .blending(let jarState) = state {
            chunks.position = [sin(shake * 40) * 0.003 * shake, 0, 0]
            let size = Float(0.5 + 0.5 * jarState.chunks)
            for child in chunks.children { child.scale = .init(repeating: 0.6 * size) }
            deck.show(1 - jarState.chunks, jarState.pressure > 0.6 ? "Easy…" : "Smooth")
        }
        splashes = splashes.compactMap { drop, velocity, time in
            let t = time + dt
            guard t < 0.7 else {
                drop.removeFromParent()
                return nil
            }
            drop.position += (velocity + [0, -1.2 * t, 0]) * dt
            return (drop, velocity, t)
        }
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}
