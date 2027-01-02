import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

/// Plate: the parts wait at the island's left end; drag each onto the plate in the ticket's order, or flick it at the
/// plate and it lands there with a squash (`PlateMachine`). A part out of turn bounces back. Then the last touch: a
/// tap drops the herbs or the heart on, and the sprinkle jar is shaken over the plate.
@MainActor
final class PlateStation: KitchenStation {
    private struct Part {
        let food: Food
        let home: SIMD3<Float>
        let model: Entity
        var onPlate = false
    }

    private static let reach: Float = 0.035
    /// Of the bowl's height, where the first part settles: down inside it, the rest stacking up to the rim.
    private static let bowlFill: Float = 0.45
    /// Metres a second along the island, toward the plate, that make a release a throw.
    private static let throwSpeed: Float = 0.25
    /// Shakes of the jar (changes of direction over the plate) that sprinkle the dish.
    private static let shakes = 3
    /// The waiting parts' row in front of the board, in metres: clear of the plate's rim at 6 cm with a part's
    /// half-width to spare, and short of the island's front edge.
    private static let rowFront: Float = 0.092
    /// From the first part to the last, centred on the plate.
    private static let rowSpan: Float = 0.11
    private let kit: StationKit
    private let root: Entity
    private let plate: SIMD3<Float>
    private let inGlass: Bool
    private var state: PlateMachine.State
    private var parts: [Part] = []
    private var tokens: [(garnish: Garnish, model: Entity, home: SIMD3<Float>)] = []
    private var dragging: Int?
    private var trail: [(point: SIMD3<Float>, at: TimeInterval)] = []
    private var press: (point: CGPoint, at: TimeInterval)?
    private var flights: [(index: Int, flight: Flight, then: Landing)] = []
    private var shaker: (lastX: Float, direction: Float, shakes: Int)?
    private var stackTop: Float
    /// Where the parts go, in the meter's words: on the plate, in the bowl or in the glass.
    private let into: String
    private let puffs: Puffs
    private var result: StepResult?
    private var reported = false

    private enum Landing {
        case place, home, garnish(Garnish)
    }

    /// `looks`: how each part looks now, from the steps before.
    init(recipe: Recipe, ticket: [Food], looks: [Food: FoodState], kit: StationKit) {
        let inGlass = recipe.inGlass
        self.kit = kit
        self.inGlass = inGlass
        root = kit.parent.group()
        plate = KitchenPlaces.board
        // The dish is put together in what it is served in, so the served dish takes its place unchanged.
        let vessel: KitchenArtTool
        if inGlass {
            vessel = .glass
            stackTop = plate.y + KitchenSizes.glassHeight * 0.6
            into = "In the glass"
        } else if recipe.inBowl {
            vessel = .bowl
            stackTop = plate.y + KitchenSizes.bowlHeight * Self.bowlFill
            into = "In the bowl"
        } else {
            vessel = .plate
            stackTop = plate.y + KitchenSizes.plateFloor
            into = "On the plate"
        }
        root.group(at: plate).addChild(KitchenArt.part(.tool(vessel), vessel.rawValue))
        state = PlateMachine.start(ticket)
        puffs = Puffs(under: root)
        // The parts wait in a row in front of the board, where the garnishes stand later: the frame then holds the
        // plate close, with nothing off at the island's end to widen it.
        let row = KitchenPlaces.board + [-Self.rowSpan / 2, 0, Self.rowFront]
        let step = ticket.count > 1 ? Self.rowSpan / Float(ticket.count - 1) : 0
        for (i, food) in ticket.enumerated().reversed() {
            let home = row + [Float(i) * step, 0, 0]
            let model = FoodLook.make(food, Self.plateLook(looks[food] ?? .raw, food: food))
            model.scale = .init(repeating: 0.6)
            model.position = home
            root.addChild(model)
            parts.append(Part(food: food, home: home, model: model))
        }
        let names = ticket.map { Self.plateTitle($0, looks[$0] ?? .raw, in: recipe) }
        kit.deck.say("Tap in order: " + names.joined(separator: ", then "))
    }

    /// What the ticket calls a food by the time it is plated: cooked batter is the cake it was baked into or a
    /// pancake, baked dough cookies.
    private static func plateTitle(_ food: Food, _ state: FoodState, in recipe: Recipe) -> String {
        guard state != .raw else { return food.title }
        if food == .batter { return recipe == .cake ? "Cake" : "Pancake" }
        if food == .dough { return "Cookies" }
        return food.title
    }

    /// Batter and dough are cooked by the time they are plated; a raw bread is served sliced.
    private static func plateLook(_ state: FoodState, food: Food) -> FoodState {
        switch state {
        case .raw: food == .bread ? .chopped : .raw
        case .chopped, .cooked, .burnt: state
        case .plated: .cooked
        }
    }

    /// The plate and the strip in front of it where the parts and then the garnishes wait, and no more: the hob on the
    /// right has no part in plating, and a wider frame makes the foods too small to tap.
    var focus: [SIMD3<Float>] {
        [plate + [-0.09, 0, Self.rowFront], plate + [0.09, 0, Self.rowFront], plate + [0.0, 0.05, -0.06]]
    }

    /// Tight round the parts and the plate and steeply from above, so the foods are big enough to tap.
    var framing: (pad: Float, rise: Float) { (0.01, 0.9) }

    var cue: GameCue? {
        switch state {
        case .placing(let ticket):
            // The ticket's next food, shown again whenever the player waits (`GameCoach`).
            guard let next = ticket.next, let part = parts.first(where: { $0.food == next && !$0.onPlate }) else {
                return nil
            }
            return GameCue(step: 60 + ticket.placed, gesture: .tap, at: part.home)
        case .garnishing:
            guard let jar = tokens.first(where: { $0.garnish == .sprinkles }) else { return nil }
            return GameCue(step: 61, gesture: .rub, at: jar.home + [0, 0.02, 0])
        case .done:
            return nil
        }
    }

    var assist: String? {
        guard case .garnishing = state else { return nil }
        return "No garnish"
    }

    func assistAct() { garnish(.none) }

    func began(_ touch: GameTouch) {
        switch state {
        case .placing:
            let open = parts.indices.filter { i in !parts[i].onPlate && !flights.contains { $0.index == i } }
            let nearest = open.min { touch.distance(to: parts[$0].home) < touch.distance(to: parts[$1].home) }
            if let nearest, touch.distance(to: parts[nearest].home) < Self.reach * 2 {
                dragging = nearest
                trail = []
                press = (touch.point, ProcessInfo.processInfo.systemUptime)
            }
        case .garnishing:
            let hit = tokens.min { touch.distance(to: $0.home) < touch.distance(to: $1.home) }
            guard let hit, touch.distance(to: hit.home) < Self.reach * 1.5 else { return }
            switch hit.garnish {
            case .sprinkles:
                shaker = (hit.model.position.x, 0, 0)
            case .herb, .heart:
                drop(hit.garnish)
            case .none:
                break
            }
        case .done:
            return
        }
    }

    func moved(_ touch: GameTouch) {
        guard let point = touch.onPlane(y: KitchenPlaces.islandTop + 0.03) else { return }
        if let dragging {
            parts[dragging].model.position = point
            trail.append((point, ProcessInfo.processInfo.systemUptime))
            if trail.count > 6 { trail.removeFirst() }
            return
        }
        guard var shaking = shaker, let jar = tokens.first(where: { $0.garnish == .sprinkles }) else { return }
        jar.model.position = point + [0, 0.04, 0]
        let direction = (point.x - shaking.lastX).sign == .minus ? Float(-1) : 1
        if abs(point.x - shaking.lastX) > 0.006 {
            if shaking.direction != 0, direction != shaking.direction {
                shaking.shakes += 1
                kit.feel.tick(0.6)
                let tones: [UInt32] = [0xE5484D, 0xF2C94C, 0x7FA7D9]
                puffs.splash(at: jar.model.position + [0, -0.01, 0], color: tones[shaking.shakes % tones.count],
                             count: 5, speed: 0.03, size: 0.0015)
            }
            shaking.direction = direction
            shaking.lastX = point.x
        }
        shaker = shaking
        if shaking.shakes >= Self.shakes { finishShaking() }
    }

    func ended(_ touch: GameTouch?) {
        if shaker != nil {
            shaker = nil
            if let jar = tokens.first(where: { $0.garnish == .sprinkles }), case .garnishing = state {
                sendHome(jar)
            }
            return
        }
        guard let dragging else { return }
        self.dragging = nil
        let tapped = isTap(touch)
        press = nil
        let model = parts[dragging].model
        let over = simd_distance(SIMD2(model.position.x, model.position.z), SIMD2(plate.x, plate.z)) < Self.reach * 1.6
        if over || tapped || thrownAtPlate(from: model.position) {
            let flight = Flight(model, to: stackPose(for: model), duration: over ? 0.2 : 0.45,
                                height: over ? 0.01 : 0.05)
            flights.append((dragging, flight, .place))
        } else {
            flights.append((dragging, Flight(model, to: homePose(dragging), duration: 0.3), .home))
        }
    }

    /// A tap on a food sends it to the plate, as a drag there does.
    private func isTap(_ touch: GameTouch?) -> Bool {
        guard let press, let touch else { return false }
        return KitchenGesture.isTap(from: press.point, at: press.at, to: touch.point)
    }

    /// Whether the finger was moving toward the plate fast enough, as it let go, for the part to fly there.
    private func thrownAtPlate(from point: SIMD3<Float>) -> Bool {
        guard let first = trail.first, let last = trail.last, last.at - first.at > 0.01 else { return false }
        let velocity = (last.point - first.point) / Float(last.at - first.at)
        let toPlate = simd_normalize(SIMD3(plate.x - point.x, 0, plate.z - point.z))
        return simd_dot(SIMD3(velocity.x, 0, velocity.z), toPlate) > Self.throwSpeed
    }

    private func stackPose(for model: Entity) -> Transform {
        var pose = model.transform
        let placed = Float(parts.filter(\.onPlate).count)
        pose.translation = [plate.x + (placed.truncatingRemainder(dividingBy: 2)) * 0.012 - 0.006, stackTop, plate.z]
        return pose
    }

    private func homePose(_ index: Int) -> Transform {
        var pose = parts[index].model.transform
        pose.translation = parts[index].home
        return pose
    }

    #if DEBUG
    /// Puts every part on the plate in the ticket's order, as taps would, for `-kitchen.stage`; the garnishes follow.
    func plateForScreenshot() {
        for index in parts.indices.sorted(by: { ticketOrder(parts[$0].food) < ticketOrder(parts[$1].food) }) {
            parts[index].model.transform = stackPose(for: parts[index].model)
            place(index)
        }
    }

    private func ticketOrder(_ food: Food) -> Int {
        guard case .placing(let plate) = state else { return 0 }
        return plate.ticket.firstIndex(of: food) ?? 0
    }
    #endif

    private func place(_ index: Int) {
        let (next, outputs) = PlateMachine.transition(state, .placed(parts[index].food))
        state = next
        for output in outputs {
            switch output {
            case .accepted:
                parts[index].onPlate = true
                stackTop += 0.005
                kit.feel.land(0.7)
                if case .garnishing = state { offerGarnishes() }
            case .refused:
                kit.feel.thump()
                kit.deck.say("Not yet: follow the ticket", for: 2)
                let back = Flight(parts[index].model, to: homePose(index), duration: 0.45, height: 0.04, spin: 1)
                flights.append((index, back, .home))
            case .finished:
                break
            }
        }
    }

    private func offerGarnishes() {
        kit.deck.say("A last touch? Tap one, or shake the sprinkles")
        // In front of the plate, on the island's free strip: the hob and its pan stand to the right.
        let row = KitchenPlaces.board + [-0.045, 0, 0.072]
        let models: [(Garnish, Entity)] = [
            (.herb, KitchenArt.part(.garnish, "herb")), (.heart, KitchenArt.part(.garnish, "heart")),
            (.sprinkles, KitchenArt.part(.tool(.shaker), "shaker")),
        ]
        for (i, (garnish, model)) in models.enumerated() {
            let home = row + [Float(i) * 0.045, 0, 0]
            let token = root.group(at: home)
            token.addChild(model)
            if garnish != .sprinkles { token.scale = .init(repeating: 1.6) }
            tokens.append((garnish, token, home))
        }
    }

    /// A tapped garnish flies onto the dish.
    private func drop(_ garnish: Garnish) {
        guard let index = tokens.firstIndex(where: { $0.garnish == garnish }) else { return }
        let token = tokens[index].model
        var onto = token.transform
        onto.translation = [plate.x + 0.004, stackTop + 0.004, plate.z + 0.004]
        onto.scale = .one
        flights.append((-1, Flight(token, to: onto, duration: 0.4, height: 0.04), .garnish(garnish)))
        kit.feel.tick(0.7)
    }

    private func finishShaking() {
        shaker = nil
        if let jar = tokens.first(where: { $0.garnish == .sprinkles }) {
            let sprinkles = KitchenArt.part(.garnish, "sprinkles")
            sprinkles.position = [plate.x, stackTop + 0.002, plate.z]
            root.addChild(sprinkles)
            sendHome(jar)
        }
        garnish(.sprinkles)
    }

    private func sendHome(_ token: (garnish: Garnish, model: Entity, home: SIMD3<Float>)) {
        let home = Transform(scale: token.model.scale, translation: token.home)
        flights.append((-1, Flight(token.model, to: home, duration: 0.3), .home))
    }

    private func garnish(_ garnish: Garnish) {
        let (next, outputs) = PlateMachine.transition(state, .garnished(garnish))
        state = next
        for case .finished(let done) in outputs {
            result = done
            kit.deck.cheer()
            kit.feel.land(0.9)
        }
    }

    func update(_ dt: Float) -> StepResult? {
        puffs.update(dt)
        var landed: [(Int, Landing)] = []
        flights = flights.compactMap { entry in
            var entry = entry
            guard entry.flight.step(dt) else { return entry }
            landed.append((entry.index, entry.then))
            return nil
        }
        for (index, then) in landed {
            switch then {
            case .place: place(index)
            case .home: break
            case .garnish(let garnish): self.garnish(garnish)
            }
        }
        if case .placing(let ticket) = state {
            kit.deck.show(Double(ticket.placed) / Double(max(ticket.ticket.count, 1)), into)
        }
        guard let result, !reported, flights.isEmpty else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}
