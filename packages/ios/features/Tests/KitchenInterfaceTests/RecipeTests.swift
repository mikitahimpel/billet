import Testing

@testable import KitchenInterface

@Suite struct RecipeTests {
  @Test func recipeIdsNeverMove() {
    #expect(Recipe.allCases.map(\.rawValue) == Array(0..<10))
    #expect(Recipe.salad.rawValue == 0)
    #expect(Recipe.smoothie.rawValue == 9)
  }

  @Test func threeRecipesNeedNothing() {
    let free = Recipe.allCases.filter { $0.needs.isEmpty }
    #expect(Set(free) == [.salad, .fruitCup, .sandwich])
  }

  @Test func theCakeNeedsTheMixerAndTheOven() {
    #expect(Recipe.cake.needs == [.mixer, .oven])
    #expect(!Recipe.cake.canCook(with: [.mixer]))
    #expect(Recipe.cake.canCook(with: [.mixer, .oven, .stove]))
  }

  @Test func everyApplianceOpensARecipe() {
    for appliance in Appliance.allCases {
      #expect(Recipe.allCases.contains { $0.needs.contains(appliance) })
    }
  }

  @Test func everyRecipeEndsOnThePlate() {
    for recipe in Recipe.allCases {
      #expect(recipe.steps.last?.technique == .plate)
      #expect(!recipe.foods.isEmpty)
    }
  }

  @Test func theBookStartsWithWhatNeedsNothing() {
    let book = Recipe.book
    #expect(book.prefix(3).allSatisfy { $0.needs.isEmpty })
    #expect(book.last == .cake)
  }

  @Test func theCatIsTemptedByFishAndEggs() {
    #expect(Recipe.fishAndPotatoes.smell == .tempting)
    #expect(Recipe.eggOnToast.smell == .tempting)
    #expect(Recipe.cookies.smell == .sweet)
    #expect(Recipe.salad.smell == .plain)
  }

  @Test func appliancePricesMatchTheDoc() {
    #expect(Appliance.allCases.map(\.price) == [600, 800, 1200, 1600])
    #expect(Appliance.allCases.map(\.price).reduce(0, +) == 4200)
  }
}

@Suite struct DishTests {
  @Test func aDishRoundTripsThroughItsMoveArguments() {
    let dish = Dish(recipe: .pancakes, stars: 2, burnt: true, garnish: .heart)
    #expect(dish.args == [3, 2, 1, 2])
    #expect(Dish(args: dish.args) == dish)
  }

  @Test func unknownRecipesAndGarnishesAreDropped() {
    #expect(Dish(args: [42, 3, 0, 0]) == nil)
    #expect(Dish(args: [0, 3, 0, 9]) == nil)
    #expect(Dish(args: [0, 3, 0]) == nil)
  }

  @Test func starsAreClampedAndComeFromTheMeanScore() {
    #expect(Dish(recipe: .salad, stars: 7, burnt: false, garnish: .none).stars == 3)
    #expect(Dish(recipe: .salad, stars: 0, burnt: false, garnish: .none).stars == 1)
    #expect(Dish.stars(for: [100, 60]) == 3)
    #expect(Dish.stars(for: [60, 50]) == 2)
    #expect(Dish.stars(for: [0, 40]) == 1)
    #expect(Dish.stars(for: []) == 1)
  }
}
