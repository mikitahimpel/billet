import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

/// Plate: the parts wait along the back of the island; drag each onto the plate in the ticket's order
/// (`PlateMachine`). A part out of turn slides back. Then one tap on a garnish, or No garnish.
@MainActor
final class PlateStation: KitchenStation {
    private struct Part {
        let food: Food
        let home: SIMD3<Float>
        let model: Entity
        var onPlate = false
    }

    private static let reach: Float = 0.035
    private let deck: GameDeck
    private let root: Entity
    private let plate: SIMD3<Float>
    private var state: PlateMachine.State
    private var parts: [Part] = []
    private var garnishes: [(Garnish, Entity)] = []
    private var dragging: Int?
    private var sliding: [(Int, Float)] = []
    private var result: StepResult?
    private var reported = false

    /// `looks`: how each part looks now, from the steps before.
    init(ticket: [Food], looks: [Food: FoodState], inGlass: Bool, under parent: Entity, deck: GameDeck) {
        self.deck = deck
        root = parent.group()
        plate = KitchenPlaces.board
        root.kitchenModel(at: plate) { b, f in KitchenProps.add(inGlass ? .glass : .plate, to: &b, in: f) }
        state = PlateMachine.start(ticket)
        // The parts wait at the island's left end, clear of the board's plate and of the hob on the right.
        let row = KitchenPlaces.board + [-0.13, 0, -0.04]
        for (i, food) in ticket.enumerated().reversed() {
            let home = row + [Float(i % 2) * 0.05, 0, Float(i / 2) * 0.05 + Float(i % 2) * 0.03]
            let look = Self.plateLook(looks[food] ?? .raw, food: food)
            parts.append(Part(food: food, home: home, model: root.food(food, look, at: home, scale: 0.7)))
        }
        deck.say("Plate it: " + ticket.map(\.title).joined(separator: ", then "))
    }

    /// Batter and dough are cooked by the time they are plated; a raw bread is served sliced.
    private static func plateLook(_ state: FoodState, food: Food) -> FoodState {
        switch state {
        case .raw: food == .bread ? .chopped : .raw
        case .chopped, .cooked, .burnt: state
        case .plated: .cooked
        }
    }

    var focus: [SIMD3<Float>] {
        [plate + [-0.08, 0, 0.05], plate + [0.22, 0, 0.05], plate + [0.05, 0.1, -0.06]]
    }

    var cue: GameCue? {
        switch state {
        case .placing(let ticket):
            guard ticket.placed == 0, ticket.mistakes == 0, let next = ticket.next,
                  let part = parts.first(where: { $0.food == next }) else { return nil }
            return GameCue(step: 60, gesture: .drag(to: plate), at: part.home)
        case .garnishing:
            return garnishes.first.map { GameCue(step: 61, gesture: .tap, at: $0.1.position) }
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
        guard let point = touch.onPlane(y: KitchenPlaces.islandTop) else { return }
        switch state {
        case .placing:
            dragging = parts.indices.filter { !parts[$0].onPlate }
                .min { simd_distance(parts[$0].home, point) < simd_distance(parts[$1].home, point) }
            if let dragging, simd_distance(parts[dragging].home, point) > Self.reach * 2 { self.dragging = nil }
        case .garnishing:
            let hit = garnishes.min { simd_distance($0.1.position, point) < simd_distance($1.1.position, point) }
            if let hit, simd_distance(hit.1.position, point) < Self.reach * 1.5 { garnish(hit.0) }
        case .done:
            return
        }
    }

    func moved(_ touch: GameTouch) {
        guard let dragging, let point = touch.onPlane(y: KitchenPlaces.islandTop) else { return }
        parts[dragging].model.position = point + [0, 0.02, 0]
    }

    func ended(_ touch: GameTouch?) {
        guard let dragging else { return }
        self.dragging = nil
        let over = simd_distance(parts[dragging].model.position - [0, 0.02, 0], plate) < Self.reach * 1.6
        guard over else {
            sliding.append((dragging, 0))
            return
        }
        let (next, outputs) = PlateMachine.transition(state, .placed(parts[dragging].food))
        state = next
        for output in outputs {
            switch output {
            case .accepted:
                parts[dragging].onPlate = true
                let placed = parts.filter(\.onPlate).count
                parts[dragging].model.position = plate + [Float(placed % 2) * 0.012 - 0.006, 0.004 + Float(placed) * 0.004, 0]
                deck.tap(0.7)
                if case .garnishing = state { offerGarnishes() }
            case .refused:
                deck.thump()
                deck.say("Not yet: follow the ticket", for: 2)
                sliding.append((dragging, 0))
            case .finished:
                break
            }
        }
    }

    private func offerGarnishes() {
        deck.say("A last touch?")
        let row = KitchenPlaces.board + [0.06, 0, 0.05]
        for (i, garnish) in [Garnish.herb, .heart, .sprinkles].enumerated() {
            let token = root.kitchenModel(at: row + [Float(i) * 0.045, 0, 0]) { b, f in
                switch garnish {
                case .herb:
                    for j in 0..<3 {
                        b.box([0.014, 0.002, 0.006], at: f.point([0, 0.003, Float(j) * 0.005]), rotation: f.rotation(.y(Float(j))),
                              KitchenFoodMesh.leafLight, roughness: 0.7)
                    }
                case .heart:
                    for side: Float in [-1, 1] { b.sphere(radius: 0.006, at: f.point([side * 0.0045, 0.008, 0]), 0xE5484D) }
                    b.box([0.009, 0.009, 0.004], at: f.point([0, 0.004, 0]), rotation: f.rotation(.z(.pi / 4)), 0xE5484D)
                case .sprinkles:
                    b.cylinder(height: 0.024, radius: 0.008, at: f.point([0, 0.012, 0]), KitchenTone.glass, roughness: 0.1)
                    b.cylinder(height: 0.004, radius: 0.0085, at: f.point([0, 0.026, 0]), KitchenTone.coral)
                case .none:
                    break
                }
            }
            garnishes.append((garnish, token))
        }
    }

    private func garnish(_ garnish: Garnish) {
        let (next, outputs) = PlateMachine.transition(state, .garnished(garnish))
        state = next
        for case .finished(let done) in outputs {
            result = done
            deck.cheer()
            deck.tap(0.9)
        }
    }

    func update(_ dt: Float) -> StepResult? {
        sliding = sliding.compactMap { index, time in
            let t = time + dt
            let part = parts[index]
            part.model.position += (part.home - part.model.position) * min(dt * 10, 1)
            return t < 0.4 ? (index, t) : nil
        }
        if case .placing(let ticket) = state {
            deck.show(Double(ticket.placed) / Double(max(ticket.ticket.count, 1)), "On the plate")
        }
        guard let result, !reported else { return nil }
        reported = true
        return result
    }

    func remove() { root.removeFromParent() }
}
