#if DEBUG
import Foundation
import KitchenInterface

/// Launch arguments for walking the kitchen in a Simulator (Debug builds only): `-kitchen.on YES` turns it on,
/// `-kitchen.owned all` stands every appliance in it, `-kitchen.visit cook:<recipe>` or `taste:<recipe>` opens the
/// corner for that recipe a moment after launch, the taste as if the partner had sent it. `-kitchen.stage <stage>`
/// then plays the recipe on its own up to that step and holds it, for screenshots without gestures.
enum KitchenLaunch {
    /// Where a cook visit stops: the first chop after one cut or after all its cuts, plating as it opens or with
    /// every part on the plate, the served dish, its result sheet, or the first step on the hob.
    enum Stage: String {
        case chop1, chop3, plating, plated, result, sheet, hob
    }

    static var stage: Stage? { UserDefaults.standard.string(forKey: "kitchen.stage").flatMap(Stage.init) }

    static var on: Bool { UserDefaults.standard.bool(forKey: "kitchen.on") }
    static var ownsAll: Bool { UserDefaults.standard.string(forKey: "kitchen.owned") == "all" }

    static var visit: KitchenVisit? {
        guard let value = UserDefaults.standard.string(forKey: "kitchen.visit") else { return nil }
        let parts = value.split(separator: ":")
        guard parts.count == 2, let id = Int(parts[1]), let recipe = Recipe(rawValue: id) else { return nil }
        switch parts[0] {
        case "cook": return .cook(recipe)
        case "taste": return .taste(Dish(recipe: recipe, stars: 3, burnt: false, garnish: .heart), n: 0, from: "Sam")
        default: return nil
        }
    }
}
#endif
