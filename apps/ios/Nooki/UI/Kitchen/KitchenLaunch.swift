#if DEBUG
import Foundation
import KitchenInterface

/// Launch arguments for walking the kitchen in a Simulator (Debug builds only): `-kitchen.on YES` turns it on,
/// `-kitchen.owned all` stands every appliance in it, `-kitchen.visit cook:<recipe>` or `taste:<recipe>` opens the
/// corner for that recipe a moment after launch, the taste as if the partner had sent it.
enum KitchenLaunch {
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
