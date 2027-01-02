import FeatureKitchen
import GamesInterface
import KitchenInterface
import RealityKit
import UIKit

/// A recipe cooked in the kitchen corner: its steps one station at a time (`CookMachine`), then the dish on the
/// island with Send to the partner and Keep it. She watches from beside the island and looks up when a step ends.
@MainActor
final class CookStage: GameStage {
    private let room: CatRoom
    private let deck: GameDeck
    private let recipe: Recipe
    private let partner: String?
    private let tell: (KitchenEvent) -> Void
    private let root: Entity
    private let spots: GameSpots
    private var state: CookMachine.State
    private var station: KitchenStation?
    private var dish: Entity?
    private var pause: Float = 0
    private var pending: (RecipeStep, Int)?
    private let feel: KitchenHaptics
    private let assets: [KitchenAsset]

    init(room: CatRoom, deck: GameDeck, recipe: Recipe, partner: String?, tell: @escaping (KitchenEvent) -> Void) {
        self.room = room
        self.deck = deck
        self.recipe = recipe
        self.partner = partner
        self.tell = tell
        spots = GameSpots(room: room)
        root = room.pivot.group()
        feel = KitchenHaptics(haptics: deck.haptics)
        assets = KitchenAsset.needed(by: recipe)
        KitchenArt.load(assets)
        state = .closed
        room.send(to: CookingKitchen.catSeat, facing: spots.facingPlayer, id: "cook-watch")
        let book = CookMachine.Book(owned: recipe.needs, partner: partner != nil)
        send(.opened(book))
        send(.picked(recipe))
    }

    private func send(_ event: CookMachine.Event) {
        let (next, outputs) = CookMachine.transition(state, event)
        state = next
        for output in outputs { perform(output) }
    }

    private func perform(_ output: CookMachine.Output) {
        switch output {
        case .play(let step, let index):
            // A short breath between steps, for the food's new look and her glance up; the first waits for the
            // models, which load while the kitchen opens.
            pending = (step, index)
            pause = index == 0 ? 0 : 0.8
        case .serve(let dish):
            // The result comes up at once, card and buttons in one entrance: the dish is queued on the table and
            // goes as soon as the room can be reached (`TableMachine`), so the player is not left watching a
            // "Sending…" line before the buttons arrive.
            tell(.served(dish))
            finish(note: partner.map { "\(recipe.title), on its way to \($0)" } ?? recipe.title)
        case .resend:
            tell(.resend)
            deck.say(partner.map { "Sending to \($0)…" })
        case .keep(let dish):
            tell(.kept(dish))
            finish(note: "\(recipe.title), kept for you")
        case .journal:
            break
        case .felt(let feel):
            switch feel {
            case .stepDone: deck.cheer()
            case .burnt: room.walker?.behavior.perform(.shake)
            case .plated: plated()
            case .sent: finish(note: partner.map { "\(recipe.title), on its way to \($0)" } ?? recipe.title)
            }
        }
    }

    private func begin(_ step: RecipeStep) {
        station?.remove()
        // A step shows its own meter once it has something to measure; the last step's must not linger meanwhile.
        deck.bar = nil
        guard case .cooking(let cooking) = state else { return }
        let looks = Dictionary(uniqueKeysWithValues: recipe.foods.map { ($0, cooking.state(of: $0)) })
        let food = step.foods.first ?? .tomato
        let kit = StationKit(parent: root, deck: deck, feel: feel)
        switch step.technique {
        case .chop: station = ChopStation(food: food, kit: kit)
        case .whisk: station = PaceStation(kind: .whisk, foods: step.foods, kit: kit)
        case .stir: station = PaceStation(kind: .stir, foods: step.foods, kit: kit)
        case .fry: station = FryStation(food: food, kit: kit)
        case .bake: station = BakeStation(foods: step.foods, kit: kit)
        case .mix: station = MixStation(foods: step.foods, kit: kit)
        case .blend: station = BlendStation(foods: step.foods, kit: kit)
        case .plate: station = PlateStation(recipe: recipe, ticket: step.foods, looks: looks, kit: kit)
        }
        #if DEBUG
        if let stage = KitchenLaunch.stage { screenshot(stage, at: step) }
        #endif
    }

    #if DEBUG
    /// Set for a step `-kitchen.stage` passes by: it ends at the next frame, done well.
    private var playsAhead = false

    /// Plays this step to the launch's stage and holds it there, or passes it by.
    private func screenshot(_ stage: KitchenLaunch.Stage, at step: RecipeStep) {
        switch stage {
        case .chop1, .chop3:
            guard step.technique == .chop, let chop = station as? ChopStation else {
                playsAhead = true
                return
            }
            chop.cutForScreenshot(stage == .chop1 ? 1 : .max)
        case .plating, .plated:
            guard step.technique == .plate, let plate = station as? PlateStation else {
                playsAhead = true
                return
            }
            if stage == .plated { plate.plateForScreenshot() }
        case .hob:
            let onHob = step.technique == .stir || step.technique == .fry
            if !onHob { playsAhead = true }
        case .result, .sheet:
            playsAhead = true
        }
    }
    #endif

    private func plated() {
        station?.remove()
        station = nil
        deck.bar = nil
        guard case .plated(let done) = state else { return }
        let served = DishLook.make(done.dish)
        served.position = KitchenPlaces.board
        root.addChild(served)
        dish = served
        deck.cheer(big: true)
        react(to: done.dish)
        let stars = String(repeating: "★", count: done.dish.stars)
        deck.say(done.dish.burnt ? "\(recipe.title), a little burnt" : "\(recipe.title) \(stars)")
        #if DEBUG
        if KitchenLaunch.stage == .sheet { send(.keep) }
        #endif
    }

    /// What she makes of the dish on the island (docs/kitchen-cooking.md, "What the cat does").
    private func react(to dish: Dish) {
        guard let walker = room.walker else { return }
        if dish.burnt {
            walker.behavior.perform(.shake)
            return
        }
        switch dish.recipe.smell {
        case .tempting:
            walker.hop()
            walker.behavior.perform(.lookUp)
        case .sweet: walker.behavior.perform(.tilt)
        case .plain: walker.behavior.perform(.slowBlink)
        }
    }

    /// The toast: its score is the dish's stars out of three.
    private func finish(note: String) {
        let stars: Int
        switch state {
        case .sent(let plated), .kept(let plated), .sending(let plated), .plated(let plated): stars = plated.dish.stars
        case .closed, .book, .cooking: stars = 3
        }
        deck.result = GameResult(game: .cook, score: stars * 100 / 3, note: note)
    }

    // MARK: GameStage

    var focus: [SIMD3<Float>] {
        if let station {
            let points = station.focus
            let center = points.reduce(SIMD3<Float>.zero, +) / Float(max(points.count, 1))
            let pad = station.framing.pad
            return points + [center + [-pad, 0, 0], center + [pad, 0, 0], center + [0, pad * 0.6, 0]]
        }
        // The served dish close and from above, about seven tenths of the screen across, so it reads at a glance; the
        // board it stands on may run past the frame. She stays out of this frame rather than standing cut in half at
        // its edge, and comes back into view with the room.
        let plate = KitchenPlaces.board
        return [plate + [-0.065, 0, 0.03], plate + [0.065, 0, 0.03], plate + [0, 0.05, -0.02]]
    }

    var seat: SIMD3<Float>? { CookingKitchen.catSeat }

    /// The served dish is looked at from higher, into the plate.
    var rise: Float { station?.framing.rise ?? Self.servedRise }

    private static let servedRise: Float = 0.8

    var cue: GameCue? { station?.cue }

    /// Toward the counter while a step is played, up at the player between steps.
    var glance: CGSize? { station != nil && pending == nil ? CGSize(width: -80, height: 60) : nil }

    var action: String? {
        if let station { return station.action }
        guard case .plated(let done) = state else { return nil }
        guard let partner else { return "Keep it" }
        return done.sendFailed ? "Try sending again" : "Send to \(partner)"
    }

    var assist: String? {
        if let station { return station.assist }
        // A dish that could not go is still queued to go, so it can no longer be kept instead.
        guard case .plated(let done) = state, partner != nil, !done.sendFailed else { return nil }
        return "Keep it"
    }

    /// What the table made of the dish this stage served.
    func answer(_ reply: KitchenReply) {
        switch reply {
        case .delivered(let dish):
            // While sending, or after a failure while it waited: `CookMachine` takes `.sent` in both.
            switch state {
            case .sending(let plated), .plated(let plated):
                if plated.dish == dish { send(.sent) }
            case .closed, .book, .cooking, .sent, .kept:
                break
            }
        case .stalled:
            guard case .sending = state else { return }
            send(.sendFailed)
            deck.say("Not sent yet. It goes as soon as you're back online")
        }
    }

    func act() {
        if let station { return station.act() }
        send(partner == nil ? .keep : .send)
    }

    func assistAct() {
        if let station { return station.assistAct() }
        send(.keep)
    }

    func began(_ touch: GameTouch) { station?.began(touch) }
    func moved(_ touch: GameTouch) { station?.moved(touch) }
    func ended(_ touch: GameTouch?) { station?.ended(touch) }

    func update(_ dt: Float) {
        if let (step, _) = pending {
            pause = max(pause - dt, 0)
            guard pause == 0, KitchenArt.isLoaded(assets) else { return }
            pending = nil
            begin(step)
            return
        }
        #if DEBUG
        if playsAhead {
            playsAhead = false
            send(.stepDone(StepResult(score: 100)))
            return
        }
        #endif
        guard let station, let result = station.update(dt) else { return }
        send(.stepDone(result))
    }

    func tearDown() {
        feel.stop()
        station?.remove()
        root.removeFromParent()
        room.walker?.go(to: nil)
    }
}
