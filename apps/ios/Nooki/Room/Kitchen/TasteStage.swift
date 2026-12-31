import GamesInterface
import KitchenInterface
import RealityKit
import UIKit

/// A dish the partner sent, waiting on the kitchen table under a cloche. A tap lifts it; she comes over to sniff and
/// shows what she makes of it; the player answers the cook with a reaction, which goes back to them.
@MainActor
final class TasteStage: GameStage {
    private static let lift: Float = 0.6
    private let room: CatRoom
    private let deck: GameDeck
    private let dish: Dish
    private let n: Int
    private let from: String
    private let tell: (KitchenEvent) -> Void
    private let root: Entity
    private let cloche: Entity
    private let at: SIMD3<Float>
    private let spots: GameSpots
    private var lifting: Float?
    private var opened = false
    private var answered = false

    init(room: CatRoom, deck: GameDeck, dish: Dish, n: Int, from: String, tell: @escaping (KitchenEvent) -> Void) {
        self.room = room
        self.deck = deck
        self.dish = dish
        self.n = n
        self.from = from
        self.tell = tell
        spots = GameSpots(room: room)
        root = room.pivot.group()
        at = CookingKitchen.lift(CookingKitchenLayout.cloche.point(.zero))
        let served = DishLook.make(dish)
        served.position = at
        root.addChild(served)
        cloche = root.group(at: at)
        cloche.addChild(KitchenArt.part(.tool(.cloche), "cloche"))
        room.send(to: Self.sniffSpot, facing: GameSpots.yaw(from: Self.sniffSpot, to: at), id: "taste-wait")
        deck.say("\(from) cooked something for you")
    }

    /// Beside the table, close enough to sniff, and level with it rather than in front: from the kitchen's camera she
    /// would otherwise stand between the player and the cloche.
    private static var sniffSpot: SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.table.point([0.17, 0, -0.02]))
    }

    var focus: [SIMD3<Float>] {
        [at + [-0.11, -0.12, 0.06], at + [0.16, -0.12, 0.1], at + [0, 0.1, 0], Self.sniffSpot + [0, 0.15, 0]]
    }

    var seat: SIMD3<Float>? { Self.sniffSpot }

    var cue: GameCue? { opened ? nil : GameCue(step: 70, gesture: .tap, at: at + [0, 0.05, 0]) }

    var glance: CGSize? { opened && !answered ? CGSize(width: -60, height: 40) : nil }

    var action: String? {
        guard opened, !answered else { return nil }
        return dish.burnt ? DishReaction.haha.title : DishReaction.heart.title
    }

    var assist: String? {
        guard opened, !answered else { return nil }
        return DishReaction.yum.title
    }

    func act() { answer(dish.burnt ? .haha : .heart) }

    func assistAct() { answer(.yum) }

    func began(_ touch: GameTouch) {
        guard !opened, touch.distance(to: at + [0, 0.04, 0]) < 0.09 else { return }
        opened = true
        lifting = 0
        deck.tap(0.8)
        let stars = String(repeating: "★", count: dish.stars)
        deck.say("\(dish.recipe.title) from \(from) \(stars)")
        react()
    }

    /// She sniffs, then shows what she makes of it (docs/kitchen-cooking.md, "What the cat does").
    private func react() {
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

    private func answer(_ reaction: DishReaction) {
        guard !answered else { return }
        answered = true
        tell(.tasted(n: n, reaction))
        deck.cheer(big: true)
        deck.result = GameResult(game: .taste, score: 100, note: "\(from) will see your \(reaction.title.lowercased())")
    }

    func update(_ dt: Float) {
        guard let time = lifting else { return }
        let t = min(time + dt, Self.lift)
        lifting = t < Self.lift ? t : nil
        let k = t / Self.lift
        cloche.position = at + [0.07 * k, 0.09 * sin(k * .pi * 0.5), 0.03 * k]
        if lifting == nil { cloche.isEnabled = false }
    }

    func moved(_ touch: GameTouch) {}

    func ended(_ touch: GameTouch?) {}

    func tearDown() {
        root.removeFromParent()
        room.walker?.go(to: nil)
    }
}
