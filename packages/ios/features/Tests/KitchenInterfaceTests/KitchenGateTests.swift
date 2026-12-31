import KitchenInterface
import Testing

struct KitchenGateTests {
  static let withPlus = KitchenGate(lockedRecipes: [], plusAppliances: Set(Appliance.allCases))
  static let lockedCake = KitchenGate(lockedRecipes: [.cake])

  @Test func cooksWhatWasBoughtWithoutPlus() {
    #expect(RecipeCard(.cookies, owned: [], gate: KitchenGate()) == .needs([.oven]))
    #expect(RecipeCard(.cookies, owned: [.oven], gate: KitchenGate()) == .cook)
    #expect(RecipeCard(.salad, owned: [], gate: KitchenGate()) == .cook)
  }

  @Test func cooksEveryRecipeWithPlusWithoutBuying() {
    for recipe in Recipe.allCases {
      #expect(RecipeCard(recipe, owned: [], gate: Self.withPlus) == .cook)
    }
  }

  @Test func showsPlusForALockedRecipeEvenWithItsAppliances() {
    #expect(RecipeCard(.cake, owned: Set(Appliance.allCases), gate: Self.lockedCake) == .plus)
    #expect(RecipeCard(.cake, owned: [], gate: Self.lockedCake) == .plus)
  }

  @Test func keepsABoughtApplianceAndSellsTheRestWithoutPlus() {
    #expect(ApplianceCard(.oven, owned: true, gate: KitchenGate()) == .owned)
    #expect(ApplianceCard(.oven, owned: true, gate: Self.withPlus) == .owned)
    #expect(ApplianceCard(.mixer, owned: false, gate: Self.withPlus) == .plus)
    #expect(ApplianceCard(.mixer, owned: false, gate: KitchenGate()) == .buy)
  }
}
