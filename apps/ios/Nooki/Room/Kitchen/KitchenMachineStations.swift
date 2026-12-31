import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

/// A food on the heat: its raw, cooked and burnt models in one place. The raw one browns by tint as the bar rises,
/// then cross-fades into the cooked one; a burn swaps in the burnt one.
@MainActor
final class HeatLook {
    /// Where on the brown bar the raw model starts to fade into the cooked one, and how long the fade is.
    private static let fadeFrom = 0.4
    private static let fadeSpan = 0.2
    let root = Entity()
    private let raw: Entity
    private let cooked: Entity
    private let burnt: Entity

    init(raw: Entity, cooked: Entity, burnt: Entity) {
        self.raw = raw
        self.cooked = cooked
        self.burnt = burnt
        for model in [raw, cooked, burnt] { root.addChild(model) }
        burnt.isEnabled = false
        show(brown: 0, flipped: false)
    }

    /// `brown` 0 raw ... 1 burnt, the side facing down; `flipped` once the browned side faces up.
    func show(brown: Double, flipped: Bool) {
        if flipped {
            raw.isEnabled = false
            cooked.isEnabled = true
            cooked.kitchenOpacity(1)
            // The second side's browning shows a little at the rim.
            Browning.apply(Float(max(brown - GoldenWindow.end, 0) / (1 - GoldenWindow.end)) * 0.5, to: cooked)
            return
        }
        let fade = Float(min(max((brown - Self.fadeFrom) / Self.fadeSpan, 0), 1))
        raw.isEnabled = fade < 1
        raw.kitchenOpacity(1 - fade)
        Browning.apply(Float(brown) * Browning.cooked / Float(GoldenWindow.start), to: raw)
        cooked.isEnabled = fade > 0
        cooked.kitchenOpacity(fade)
    }

    func burn() {
        raw.isEnabled = false
        cooked.isEnabled = false
        burnt.isEnabled = true
    }
}

// MARK: - Fry

/// Fry in the pan on the hob (`HeatMachine`): it browns on its own; a flick up tosses it, and the pan, which slides
/// under the finger, catches it as it comes down. A landing off the middle costs a little and the food slides back in.
@MainActor
final class FryStation: KitchenStation {
    /// Points up the screen, within `flickTime`, that toss the food.
    private static let flick: CGFloat = 38
    private static let flickTime: TimeInterval = 0.3
    private static let flight: Float = 0.8
    /// How far a toss may drift sideways, so the catch asks for a move.
    private static let drift: Float = 0.016
    private static let slide: Float = 0.045
    private let kit: StationKit
    private let root: Entity
    private let food: Food
    private let ring: SIMD3<Float>
    private var state: HeatMachine.State
    private let pan: Entity
    private var panX: Spring<SIMD2<Float>>
    private let look: HeatLook
    private let puffs: Puffs
    private var flipped = false
    private var toss: Flight?
    private var landX: Float = 0
    private var settle = Spring<SIMD2<Float>>(scalar: 0, stiffness: 120, damping: 16)
    private var start: (point: CGPoint, at: TimeInterval)?
    private var result: StepResult?
    private var reported = false
    private var tossedOnce = false
    private var burnt = false

    init(food: Food, kit: StationKit) {
        self.food = food
        self.kit = kit
        root = kit.parent.group()
        ring = KitchenPlaces.ring
        pan = root.group(at: ring)
        pan.addChild(KitchenArt.part(.tool(.pan), "pan"))
        panX = Spring(scalar: ring.x, stiffness: 300, damping: 28)
        let looks = FoodLook.onHeat(food, baking: false)
        look = HeatLook(raw: looks.raw, cooked: looks.cooked, burnt: looks.burnt)
        root.addChild(look.root)
        puffs = Puffs(under: root)
        let sides = food == .egg ? 1 : 2
        state = HeatMachine.start(.fry(sides: sides))
        ringGlow(true)
        kit.deck.say("When it turns golden, tap or flick up to toss it")
    }

    private var foodHome: SIMD3<Float> { [panX.x, ring.y + KitchenSizes.panFloor, ring.z] }

    var focus: [SIMD3<Float>] {
        [ring + [-0.08, 0, 0.04], ring + [0.1, 0, 0.04], ring + [0, 0.12, 0]]
    }

    var cue: GameCue? {
        // Shown when it is time, not before: the hand teaches the moment as well as the move.
        guard case .cooking(let pan) = state, pan.inWindow, !pan.airborne else { return nil }
        return GameCue(step: 30 + pan.sides.count, gesture: .tap, at: foodHome + [0, 0.01, 0.02])
    }

    func began(_ touch: GameTouch) {
        start = (touch.point, ProcessInfo.processInfo.systemUptime)
        slidePan(touch)
    }

    func moved(_ touch: GameTouch) {
        slidePan(touch)
        guard let start, start.point.y - touch.point.y > Self.flick,
              ProcessInfo.processInfo.systemUptime - start.at < Self.flickTime else { return }
        self.start = nil
        tossUp()
    }

    /// A tap tosses as a flick does.
    func ended(_ touch: GameTouch?) {
        defer { start = nil }
        guard let start, let touch else { return }
        if KitchenGesture.isTap(from: start.point, at: start.at, to: touch.point) { tossUp() }
    }

    private func slidePan(_ touch: GameTouch) {
        guard let point = touch.onPlane(y: ring.y) else { return }
        panX.goal = min(max(point.x, ring.x - Self.slide), ring.x + Self.slide)
    }

    private func tossUp() {
        let (next, outputs) = HeatMachine.transition(state, .turned)
        state = next
        guard outputs.contains(where: { if case .tossed = $0 { true } else { false } }) else { return }
        tossedOnce = true
        kit.feel.tick(0.8)
        landX = foodHome.x + .random(in: -Self.drift...Self.drift)
        var top = look.root.transform
        top.translation = [landX, ring.y + KitchenSizes.panFloor, ring.z]
        toss = Flight(look.root, to: top, duration: Self.flight, height: 0.08, spin: 0.5)
    }

    private func land() {
        let off = Double(abs(landX - panX.x) / (KitchenSizes.panRadius * 0.8))
        let (next, outputs) = HeatMachine.transition(state, .landed(off: off))
        state = next
        settle.x = landX - panX.x
        settle.goal = 0
        kit.feel.land(off < 0.4 ? 0.7 : 0.9)
        handle(outputs)
    }

    private func handle(_ outputs: [HeatMachine.Output]) {
        for output in outputs {
            switch output {
            case .tossed:
                break
            case .flipped(let score):
                flipped = true
                if score >= 90 { kit.deck.cheer() }
                if score < 60 { kit.deck.say("Caught it! Toss a little sooner or later for golden", for: 2.5) }
            case .burnt:
                burnt = true
                look.burn()
                kit.feel.thump()
                puffs.rise(at: foodHome + [0, 0.01, 0], color: 0x5A524C, size: 0.008, count: 6)
                kit.deck.say("Oops, a little too long. Still edible!", for: 3)
            case .finished(let done):
                result = done
            }
        }
    }

    func update(_ dt: Float) -> StepResult? {
        let (next, outputs) = HeatMachine.transition(state, .tick(Double(dt)))
        state = next
        handle(outputs)
        panX.step(dt)
        pan.position.x = panX.x
        settle.step(dt)
        puffs.update(dt)
        if var flight = toss {
            if flight.step(dt) {
                toss = nil
                land()
            } else {
                toss = flight
                // Over the top the browned side comes round to face up.
                if flight.time > Self.flight / 2, !flipped { look.show(brown: 0, flipped: true) }
            }
        } else {
            look.root.position = foodHome + [settle.x, 0, 0]
        }
        if case .cooking(let pan) = state {
            if !burnt { look.show(brown: pan.brown, flipped: flipped) }
            kit.feel.hum(pan.airborne ? 0 : Float(0.15 + pan.brown * 0.35), sharpness: 0.6)
            let label = pan.inWindow ? "Toss it!" : (pan.brown > GoldenWindow.end ? "Hurry!" : "Browning")
            kit.deck.show(min(pan.brown, 1), label)
            if pan.brown > GoldenWindow.end, Float.random(in: 0...1) < 0.1 {
                puffs.rise(at: foodHome + [0, 0.008, 0], color: 0xB8AFA6, size: 0.006)
            }
        } else {
            kit.feel.hum(0)
        }
        guard let result, !reported, toss == nil else { return nil }
        reported = true
        return result
    }

    private func ringGlow(_ on: Bool) {
        let ember = UIColor(hex: 0xFF8C59)
        kit.fixture("stove")?.kitchenPart("ring1")?.kitchenTint(on ? ember : .white)
    }

    func remove() {
        kit.feel.stop()
        ringGlow(false)
        root.removeFromParent()
    }
}

// MARK: - Bake

/// Bake in the oven (`HeatMachine`): the food browns on the tray behind the door's window, which glows as it turns
/// golden. The player pulls the door down by its handle; past its catch it clicks, opens and the tray slides out.
@MainActor
final class BakeStation: KitchenStation {
    /// Points of pull that open the door all the way, and the share of it where it catches.
    private static let pull: CGFloat = 130
    private static let detent: Float = 0.55
    private static let openAngle: Float = 1.45
    /// The door's hinge, in the oven's frame: its foot, on the front.
    private static let hinge = SIMD3<Float>(0, 0.012, 0.066)
    private let kit: StationKit
    private let root: Entity
    private let oven: SIMD3<Float>
    private var state = HeatMachine.start(.bake)
    private let door: Entity?
    private let window: Entity?
    private var angle = Spring<SIMD2<Float>>(scalar: 0, stiffness: 160, damping: 14)
    private var grab: (point: CGPoint, from: Float, at: TimeInterval)?
    private var opened = false
    private let tray: Entity
    private let looks: [HeatLook]
    private let puffs: Puffs
    private var result: StepResult?
    private var reported = false

    init(foods: [Food], kit: StationKit) {
        self.kit = kit
        root = kit.parent.group()
        oven = KitchenPlaces.appliance(.oven)
        let fixture = kit.fixture("oven")
        if let fixture, let doorPart = fixture.kitchenPart("door") {
            let parts = [doorPart] + [fixture.kitchenPart("window")].compactMap { $0 }
            let pivot = fixture.kitchenPivot(name: "oven.hinge", at: Self.hinge, parts: parts)
            door = pivot
        } else {
            door = nil
        }
        window = fixture?.kitchenPart("window")
        tray = root.group(at: oven + KitchenSizes.ovenRack)
        let trayModel = KitchenArt.part(.tool(.tray), "tray")
        trayModel.scale = .init(repeating: 0.8)
        tray.addChild(trayModel)
        var looks: [HeatLook] = []
        for (i, food) in foods.enumerated() {
            let set = FoodLook.onHeat(food, baking: true)
            let look = HeatLook(raw: set.raw, cooked: set.cooked, burnt: set.burnt)
            look.root.scale = .init(repeating: food == .dough ? 0.42 : 0.62)
            look.root.position = [Float(i) * 0.04 - Float(foods.count - 1) * 0.02, 0.004, 0]
            tray.addChild(look.root)
            looks.append(look)
        }
        self.looks = looks
        puffs = Puffs(under: root)
        kit.deck.say("When it turns golden, tap the oven or pull the door down")
    }

    private var handlePoint: SIMD3<Float> { oven + [0, 0.09, 0.075] }

    var focus: [SIMD3<Float>] {
        [oven + [-0.1, -0.06, 0.06], oven + [0.1, -0.06, 0.06], oven + [0, 0.14, 0]]
    }

    var cue: GameCue? {
        guard case .cooking(let pan) = state, pan.inWindow, grab == nil else { return nil }
        return GameCue(step: 31, gesture: .drag(to: handlePoint + [0, -0.05, 0.05]), at: handlePoint)
    }

    /// The door is the control; with VoiceOver on, a button opens it too.
    var action: String? {
        guard UIAccessibility.isVoiceOverRunning, case .cooking = state else { return nil }
        return "Open the oven"
    }

    func act() { open() }

    func began(_ touch: GameTouch) {
        // Anywhere on the oven: the whole front is the handle.
        guard !opened, touch.distance(to: oven + [0, 0.05, 0.07]) < 0.14 else { return }
        grab = (touch.point, angle.x, ProcessInfo.processInfo.systemUptime)
    }

    func moved(_ touch: GameTouch) {
        guard let grab, !opened else { return }
        let share = Float((touch.point.y - grab.point.y) / Self.pull) + grab.from / Self.openAngle
        angle.goal = min(max(share, 0), 1) * Self.openAngle
        angle.x = angle.goal
        if share >= Self.detent { open() }
    }

    func ended(_ touch: GameTouch?) {
        guard let grab else { return }
        self.grab = nil
        guard !opened else { return }
        // A tap on the oven opens it as a pull does.
        if let touch, KitchenGesture.isTap(from: grab.point, at: grab.at, to: touch.point) {
            open()
            return
        }
        // Let go before the catch, it swings shut.
        angle.goal = 0
        kit.feel.land(0.3)
    }

    private func open() {
        guard !opened else { return }
        opened = true
        grab = nil
        kit.feel.detent()
        angle.goal = Self.openAngle
        let (next, outputs) = HeatMachine.transition(state, .turned)
        state = next
        handle(outputs)
        puffs.rise(at: oven + [0, 0.07, 0.07], color: 0xFFFFFF, size: 0.01, count: 4)
    }

    private func handle(_ outputs: [HeatMachine.Output]) {
        for output in outputs {
            switch output {
            case .tossed:
                break
            case .flipped(let score):
                if score >= 90 { kit.deck.cheer() }
            case .burnt:
                for look in looks { look.burn() }
                kit.feel.thump()
                puffs.rise(at: oven + [0, 0.14, 0.02], color: 0x5A524C, size: 0.01, count: 6)
                kit.deck.say("Oops, a little too long. Still edible!", for: 3)
                open()
            case .finished(let done):
                result = done
            }
        }
    }

    func update(_ dt: Float) -> StepResult? {
        let (next, outputs) = HeatMachine.transition(state, .tick(Double(dt)))
        state = next
        handle(outputs)
        angle.step(dt)
        door?.orientation = simd_quatf(angle: angle.x, axis: [1, 0, 0])
        puffs.update(dt)
        let out = opened ? min(angle.x / Self.openAngle, 1) : 0
        tray.position = oven + KitchenSizes.ovenRack + [0, 0, out * 0.07]
        if case .cooking(let pan) = state {
            for look in looks { look.show(brown: pan.brown, flipped: false) }
            let glow = Float(min(pan.brown / GoldenWindow.start, 1))
            let warm = Browning.color([1, 1 - 0.2 * glow, 1 - 0.45 * glow])
            window?.kitchenTint(warm)
            let label = pan.inWindow ? "Open it!" : (pan.brown > GoldenWindow.end ? "Hurry!" : "Baking")
            kit.deck.show(min(pan.brown, 1), label)
        }
        guard let result, !reported, angle.settled || angle.x > Self.openAngle * 0.95 else { return nil }
        reported = true
        return result
    }

    func remove() {
        door?.orientation = simd_quatf()
        window?.kitchenTint(.white)
        root.removeFromParent()
    }
}

// MARK: - Mix

/// The stand mixer (`MixMachine`): the tray's speed dial sets its lever, notch by notch, against the wander; the
/// ticket's parts wait on the island and are flicked up into the bowl one by one as the batter is ready for each.
@MainActor
final class MixStation: KitchenStation {
    private static let notches = 8
    /// Points up the screen that throw a held part into the bowl.
    private static let flick: CGFloat = 30
    private let kit: StationKit
    private let root: Entity
    private let foods: [Food]
    private let mixer: SIMD3<Float>
    private let bowl: SIMD3<Float>
    private var state: MixMachine.State
    private var notch = 0
    private var parts: [(model: Entity, home: SIMD3<Float>)] = []
    private var holding: (index: Int, start: CGPoint, at: TimeInterval)?
    private var flying: [(index: Int, flight: Flight, into: Bool)] = []
    private let batter: Entity
    private var lumpy: Entity?
    private let beater: Entity?
    private let knob: Entity?
    private let knobHome: SIMD3<Float>
    private let puffs: Puffs
    private var clock: Float = 0
    private var result: StepResult?
    private var reported = false

    init(foods: [Food], kit: StationKit) {
        self.foods = foods
        self.kit = kit
        root = kit.parent.group()
        mixer = KitchenPlaces.appliance(.mixer)
        bowl = mixer + KitchenSizes.mixerBowl
        state = MixMachine.start(parts: foods.count, seed: UInt64(Date().timeIntervalSince1970))
        let fixture = kit.fixture("mixer")
        beater = fixture.flatMap { f in
            f.kitchenPart("beater").map {
                f.kitchenPivot(name: "mixer.beater", at: KitchenSizes.mixerBowl, parts: [$0])
            }
        }
        knob = fixture?.kitchenPart("knob")
        knobHome = knob?.position ?? .zero
        batter = root.group(at: bowl + [0, 0.002, 0])
        batter.scale = .init(repeating: 0.9)
        batter.isEnabled = false
        puffs = Puffs(under: root)
        let row = KitchenPlaces.board + [-0.08, 0, -0.08]
        for (i, food) in foods.enumerated() {
            let home = row + [Float(i) * 0.055, 0, 0]
            let model = Self.shelfModel(food)
            model.position = home
            root.addChild(model)
            parts.append((model, home))
        }
        let first = foods.first?.title.lowercased() ?? "first part"
        kit.deck.say("Tap the \(first) to drop it in, then slide the speed into the green")
        kit.deck.dialMoved = { [weak self] in self?.setLever($0) }
    }

    /// How a part waits on the island: the batter in its bowl, an egg whole, fruit cut.
    private static func shelfModel(_ food: Food) -> Entity {
        let model = Entity()
        switch food {
        case .batter:
            model.addChild(KitchenArt.part(.tool(.bowl), "bowl"))
            model.addChild(KitchenArt.part(.food(.batter), "lumpy"))
            model.scale = .init(repeating: 0.6)
        case .egg:
            model.addChild(FoodLook.make(.egg, .raw))
        case .tomato, .cucumber, .carrot, .potato, .strawberry, .banana, .bread, .cheese, .fish, .dough:
            let cut = FoodLook.make(food, .chopped)
            cut.scale = .init(repeating: 0.6)
            model.addChild(cut)
        }
        return model
    }

    var focus: [SIMD3<Float>] {
        let shelf = (parts.first?.home ?? bowl) + [0, 0, 0.03]
        return [bowl + [-0.1, -0.02, 0.04], bowl + [0.1, -0.02, 0.04], bowl + [0, 0.13, 0], shelf]
    }

    private var mixerState: MixMachine.Mixer? {
        guard case .mixing(let mixer) = state else { return nil }
        return mixer
    }

    var cue: GameCue? {
        guard let mixer = mixerState else { return nil }
        guard mixer.added < mixer.ready, mixer.waiting, parts.indices.contains(mixer.added), holding == nil else {
            return nil
        }
        return GameCue(step: 40 + mixer.added, gesture: .tap, at: parts[mixer.added].home)
    }

    func began(_ touch: GameTouch) {
        guard let mixer = mixerState else { return }
        guard parts.indices.contains(mixer.added), touch.distance(to: parts[mixer.added].home) < 0.05,
              !flying.contains(where: { $0.index == mixer.added }) else { return }
        holding = (mixer.added, touch.point, ProcessInfo.processInfo.systemUptime)
    }

    func moved(_ touch: GameTouch) {
        guard let holding else { return }
        if let point = touch.onPlane(y: KitchenPlaces.islandTop + 0.03) {
            parts[holding.index].model.position = point
        }
        if holding.start.y - touch.point.y > Self.flick { throwIn(holding.index) }
    }

    /// The dial slid to `raw`: the lever snaps to its notches, with a detent at each.
    private func setLever(_ raw: Double) {
        guard mixerState != nil else { return }
        let step = 1 / Double(Self.notches)
        let snapped = (min(max(raw, 0), 1) / step).rounded() * step
        let now = Int((snapped / step).rounded())
        if now != notch {
            notch = now
            kit.feel.detent()
        }
        state = MixMachine.transition(state, .lever(snapped)).0
    }

    func ended(_ touch: GameTouch?) {
        guard let holding else { return }
        self.holding = nil
        // A tap on the food drops it in, as a flick does.
        if let touch, KitchenGesture.isTap(from: holding.start, at: holding.at, to: touch.point) {
            throwIn(holding.index)
            return
        }
        let model = parts[holding.index].model
        var home = model.transform
        home.translation = parts[holding.index].home
        flying.append((holding.index, Flight(model, to: home, duration: 0.3), false))
    }

    private func throwIn(_ index: Int) {
        holding = nil
        let model = parts[index].model
        var into = model.transform
        into.translation = bowl + [0, 0.03, 0]
        into.scale = model.scale * 0.6
        flying.append((index, Flight(model, to: into, duration: 0.5, height: 0.08), true))
        kit.feel.tick(0.7)
    }

    private func landed(_ index: Int) {
        let (next, outputs) = MixMachine.transition(state, .drop)
        state = next
        parts[index].model.isEnabled = false
        kit.feel.land(0.6)
        puffs.splash(at: bowl + [0, 0.035, 0], color: 0xF4E2B0, count: 5, speed: 0.05)
        guard outputs.contains(.added(index)) else { return }
        if index == 0 || !batter.isEnabled {
            batter.isEnabled = true
            batter.addChild(KitchenArt.part(.food(.batter), "smooth"))
            let lumps = KitchenArt.part(.food(.batter), "lumpy")
            lumps.position.y = 0.0004
            batter.addChild(lumps)
            lumpy = lumps
        }
        let following = index + 1
        guard foods.indices.contains(following) else { return }
        kit.deck.say("Now mix, then tap the \(foods[following].title.lowercased()) to add it")
    }

    func update(_ dt: Float) -> StepResult? {
        clock += dt
        let (next, outputs) = MixMachine.transition(state, .tick(Double(dt)))
        state = next
        for case .finished(let done) in outputs {
            result = done
            kit.deck.dial = nil
            kit.deck.cheer()
        }
        flying = flying.compactMap { entry in
            var entry = entry
            guard entry.flight.step(dt) else { return entry }
            if entry.into { landed(entry.index) }
            return nil
        }
        puffs.update(dt)
        if let mixer = mixerState { show(mixer, dt) }
        guard let result, !reported, flying.isEmpty else { return nil }
        reported = true
        kit.feel.stop()
        return result
    }

    private func show(_ mixer: MixMachine.Mixer, _ dt: Float) {
        let speed = Float(mixer.speed)
        beater?.orientation = simd_quatf(angle: clock * speed * 40, axis: [0, 1, 0])
        knob?.position = knobHome + [0, 0, (0.5 - Float(mixer.lever)) * 0.024]
        kit.feel.hum(batter.isEnabled ? speed * 0.35 : 0, sharpness: 0.5)
        lumpy?.kitchenOpacity(Float(max(1 - mixer.progress * 1.3, 0)))
        batter.position.y = bowl.y + 0.002 + sin(clock * 30) * speed * 0.0008
        if speed > Float(0.68), batter.isEnabled, Float.random(in: 0...1) < 0.05 {
            puffs.splash(at: bowl + [0, 0.04, 0], color: 0xF4E2B0, count: 3, speed: 0.09)
        }
        // The waiting part bobs: the hand teaches the throw, the bob says which.
        if parts.indices.contains(mixer.added), holding?.index != mixer.added,
           !flying.contains(where: { $0.index == mixer.added }), mixer.added < mixer.ready {
            parts[mixer.added].model.position = parts[mixer.added].home + [0, abs(sin(clock * 5)) * 0.008, 0]
        }
        kit.deck.show(GameDial(label: "Speed", value: mixer.lever, actual: mixer.speed, band: MixMachine.band,
                               notches: Self.notches))
        if mixer.waiting, mixer.added < mixer.parts, foods.indices.contains(mixer.added) {
            kit.deck.show(mixer.progress, foods[mixer.added].title)
        } else {
            // How the speed reads is the dial's to say; the meter only counts the batter coming together.
            kit.deck.show(mixer.progress, "Mixing")
        }
    }

    func remove() {
        kit.feel.stop()
        beater?.orientation = simd_quatf()
        knob?.position = knobHome
        kit.deck.dial = nil
        kit.deck.dialMoved = { _ in }
        root.removeFromParent()
    }
}

// MARK: - Blend

/// The blender (`BlendMachine`): pressing and holding runs the motor, the jar shakes and its contents spin down into a
/// smoothie; holding on too long makes the lid wobble, then lift and splash. Short bursts blend it clean.
@MainActor
final class BlendStation: KitchenStation {
    /// The lid's middle, in the blender's frame, for its wobble.
    private static let lidPivot = SIMD3<Float>(0, 0.141, 0)
    /// The smoothie's width as a share of the jar's: room for the glass walls.
    private static let fillShare: Float = 0.95
    /// For a jar whose size is not known yet, and the bounds a measured one is held to.
    private static let fillRadiusFallback: Float = 0.03
    private static let fillRadiusRange: ClosedRange<Float> = 0.022...0.045
    /// How high the smoothie stands once blended, in metres.
    private static let fullHeight: Float = 0.055
    /// Seen through the glass: dense enough for a colour, thin enough to show the bits in it.
    private static let liquidOpacity: Float = 0.72
    /// The foam cap's height as a share of its width, at rest; the vortex pulls its middle down while the motor runs.
    private static let foamRise: Float = 0.2
    private static let foamChurn: Float = 0.55
    private static let bitCount = 16
    private let kit: StationKit
    private let root: Entity
    private let base: SIMD3<Float>
    private var state = BlendMachine.start
    private let fixture: Entity?
    private let lid: Entity?
    private let blades: Entity?
    private let button: Entity?
    private let buttonHome: SIMD3<Float>
    private let jar: Entity?
    private let chunks: Entity
    private let floorY: Float
    private let fillRadius: Float
    private let fill: ModelEntity
    private let foam: ModelEntity
    /// Fruit bits held in the smoothie, turning with the vortex: each with its height as a share of the fill's.
    private let swirl: Entity
    private var bits: [(model: Entity, share: Float)] = []
    private let puffs: Puffs
    private var spin: Float = 0
    private var lidPop: Float = 0
    private var clock: Float = 0
    private var result: StepResult?
    private var reported = false
    private var touched = false

    init(foods: [Food], kit: StationKit) {
        self.kit = kit
        root = kit.parent.group()
        base = KitchenPlaces.appliance(.blender)
        fixture = kit.fixture("blender")
        lid = fixture.flatMap { f in
            f.kitchenPart("lid").map { f.kitchenPivot(name: "blender.lid", at: Self.lidPivot, parts: [$0]) }
        }
        blades = fixture?.kitchenPart("blades")
        button = fixture?.kitchenPart("button")
        buttonHome = button?.position ?? .zero
        jar = fixture?.kitchenPart("jar")
        let floor = base + [0, KitchenSizes.blenderJarBase + 0.008, 0]
        chunks = root.group(at: floor)
        for (i, food) in foods.enumerated() {
            let cut = FoodLook.make(food, .chopped)
            cut.scale = .init(repeating: 0.55)
            cut.position = [Float(i) * 0.012 - 0.006, Float(i) * 0.012, 0]
            chunks.addChild(cut)
        }
        floorY = floor.y
        // Front to back: the jar's width across takes in its handle.
        let depth = jar?.visualBounds(relativeTo: root).extents.z ?? 0
        let measured = depth > 0 ? depth / 2 * Self.fillShare : Self.fillRadiusFallback
        fillRadius = min(max(measured, Self.fillRadiusRange.lowerBound), Self.fillRadiusRange.upperBound)
        let berry = foods.contains(.strawberry)
        var liquid = Clay.matte(berry ? 0xEE8C9C : 0xF2DFA0, roughness: 0.18)
        liquid.clearcoat = .init(floatLiteral: 0.6)
        fill = root.cylinder(1, 1, liquid, at: floor)
        fill.scale = [fillRadius, 0.0001, fillRadius]
        fill.kitchenOpacity(Self.liquidOpacity)
        foam = root.sphere(fillRadius * 0.97, Clay.matte(berry ? 0xF9D9DF : 0xFBF1D2, roughness: 0.95), at: floor,
                           scale: [1, Self.foamRise, 1])
        foam.isEnabled = false
        swirl = root.group(at: floor)
        let tones: [UInt32] = foods.flatMap { food -> [UInt32] in
            food == .strawberry ? [0xB8283F, 0xD94660, 0x4A3020] : [0xF3E6A8]
        }
        for i in 0..<Self.bitCount {
            let turn = Float(i) * 2.4
            let out = fillRadius * (0.5 + 0.42 * (Float(i) * 0.37).truncatingRemainder(dividingBy: 1))
            let size = 0.0032 + 0.0024 * (Float(i) * 0.53).truncatingRemainder(dividingBy: 1)
            let bit = swirl.sphere(size, Clay.matte(tones[i % max(tones.count, 1)], roughness: 0.6),
                                   at: [cos(turn) * out, 0, sin(turn) * out], scale: [1, 0.7, 1])
            bit.isEnabled = false
            bits.append((bit, (Float(i) * 0.618).truncatingRemainder(dividingBy: 1)))
        }
        puffs = Puffs(under: root)
        kit.deck.say("Press and hold to blend, in short bursts")
    }

    private var buttonPoint: SIMD3<Float> { base + [0, 0.02, 0.045] }

    var focus: [SIMD3<Float>] {
        [base + [-0.08, -0.02, 0.05], base + [0.08, -0.02, 0.05], base + [0, 0.17, 0]]
    }

    var cue: GameCue? {
        guard !touched else { return nil }
        return GameCue(step: 50, gesture: .hold, at: buttonPoint)
    }

    func began(_ touch: GameTouch) {
        touched = true
        state = BlendMachine.transition(state, .pressed).0
        button?.position = buttonHome + [0, 0, -0.003]
        kit.feel.detent()
    }

    func ended(_ touch: GameTouch?) {
        state = BlendMachine.transition(state, .released).0
        button?.position = buttonHome
    }

    func update(_ dt: Float) -> StepResult? {
        clock += dt
        let (next, outputs) = BlendMachine.transition(state, .tick(Double(dt)))
        state = next
        for output in outputs {
            switch output {
            case .spilled:
                kit.feel.thump()
                lidPop = 1
                puffs.splash(at: base + [0, 0.14, 0], color: 0xF29AA8, count: 8, speed: 0.1)
                kit.deck.say("Whoa, the lid lifted! Let go sooner", for: 2.5)
            case .finished(let done):
                result = done
                chunks.isEnabled = false
                kit.deck.cheer()
            }
        }
        puffs.update(dt)
        show(dt)
        guard let result, !reported, lidPop == 0 else { return nil }
        reported = true
        kit.feel.stop()
        return result
    }

    private func show(_ dt: Float) {
        let jarState: BlendMachine.Jar
        switch state {
        case .blending(let jar): jarState = jar
        case .done(let jar, _): jarState = jar
        }
        let running = jarState.running
        spin += (running ? 60 : 0) * dt
        blades?.orientation = simd_quatf(angle: spin, axis: [0, 1, 0])
        // The vortex: the chunks swirl round and shrink; the smoothie rises.
        chunks.orientation = simd_quatf(angle: spin * 0.3, axis: [0, 1, 0])
        let size = Float(0.4 + 0.6 * jarState.chunks)
        for child in chunks.children { child.scale = .init(repeating: 0.55 * size) }
        showSmoothie(height: max(Float(1 - jarState.chunks) * Self.fullHeight, 0.0001), running: running)
        let shake: Float = running ? 0.0012 : 0
        let jitter = SIMD3<Float>(sin(clock * 90) * shake, 0, cos(clock * 77) * shake)
        jar?.position = jitter
        let wobble: Float = jarState.wobbling && running ? 0.12 : 0
        lidPop = max(lidPop - dt * 1.6, 0)
        let pop = sin(lidPop * .pi) * 0.03
        lid?.position = Self.lidPivot + [0, pop, 0]
        lid?.orientation = simd_quatf(angle: sin(clock * 40) * wobble + lidPop * 0.4, axis: [0, 0, 1])
        kit.feel.hum(running ? Float(0.35 + jarState.pressure * 0.6) : 0, sharpness: 0.85)
        let label = jarState.wobbling ? "Let go!" : (running ? "Blending" : "Hold")
        kit.deck.show(1 - jarState.chunks, label)
    }

    /// The smoothie at `height`: its body, the foam cap on it, and the bits under its top, all turning with the blades.
    private func showSmoothie(height: Float, running: Bool) {
        fill.scale = [fillRadius, height, fillRadius]
        fill.position.y = floorY + height / 2
        let foamMinimum: Float = 0.004
        foam.isEnabled = height > foamMinimum
        foam.position.y = floorY + height
        let rise = Self.foamRise * (running ? Self.foamChurn : 1)
        foam.scale = [fillRadius * 0.97, fillRadius * 0.97 * rise, fillRadius * 0.97]
        foam.orientation = simd_quatf(angle: spin * 0.5, axis: [0, 1, 0])
        swirl.orientation = simd_quatf(angle: spin * 0.6, axis: [0, 1, 0])
        // A bit shows once the smoothie has risen past it, and keeps clear of the foam on top.
        let underFoam: Float = 0.004
        for bit in bits {
            let y = bit.share * height
            bit.model.position.y = y
            bit.model.isEnabled = y < height - underFoam
        }
    }

    func remove() {
        kit.feel.stop()
        lid?.orientation = simd_quatf()
        lid?.position = Self.lidPivot
        blades?.orientation = simd_quatf()
        button?.position = buttonHome
        jar?.position = .zero
        root.removeFromParent()
    }
}

extension Entity {
    /// A pivot at `point` (in this entity's space) holding `parts`, made once: the parts then turn about it. A second
    /// call finds the one made before.
    func kitchenPivot(name: String, at point: SIMD3<Float>, parts: [Entity]) -> Entity {
        if let made = findEntity(named: name) { return made }
        let pivot = Entity()
        pivot.name = name
        pivot.position = point
        addChild(pivot)
        for part in parts { part.setParent(pivot, preservingWorldTransform: true) }
        return pivot
    }
}
