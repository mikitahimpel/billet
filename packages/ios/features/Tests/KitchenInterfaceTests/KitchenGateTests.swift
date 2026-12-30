import KitchenInterface
import Testing

struct KitchenGateTests {
  static let gate = KitchenGate(lockedRecipes: [.cake], lockedAppliances: [.mixer])

  @Test func opensEveryRecipeAndApplianceWithNothingLocked() {
    let owned = Set(Appliance.allCases)
    for recipe in Recipe.allCases {
      #expect(RecipeCard(recipe, owned: owned, gate: KitchenGate()) == .cook)
    }
    for appliance in Appliance.allCases {
      #expect(ApplianceCard(appliance, owned: false, gate: KitchenGate()) == .buy)
    }
  }

  @Test func showsPlusForALockedRecipeEvenWithItsAppliances() {
    #expect(RecipeCard(.cake, owned: Set(Appliance.allCases), gate: Self.gate) == .plus)
    #expect(RecipeCard(.cake, owned: [], gate: Self.gate) == .plus)
  }

  @Test func asksForTheMissingAppliancesOfAnOpenRecipe() {
    #expect(RecipeCard(.cookies, owned: [], gate: Self.gate) == .needs([.oven]))
    #expect(RecipeCard(.cookies, owned: [.oven], gate: Self.gate) == .cook)
    #expect(RecipeCard(.salad, owned: [], gate: Self.gate) == .cook)
  }

  @Test func keepsAnOwnedApplianceAndLocksOnlyAListedOne() {
    #expect(ApplianceCard(.mixer, owned: true, gate: Self.gate) == .owned)
    #expect(ApplianceCard(.mixer, owned: false, gate: Self.gate) == .plus)
    #expect(ApplianceCard(.oven, owned: false, gate: Self.gate) == .buy)
  }
}
