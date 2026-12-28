import BilletKit
import KitchenInterface

/// One sitting in the kitchen: the recipe book, the recipe's steps one minigame at a time, the
/// plate, then sending the dish to the partner or keeping it. A step always ends and the recipe
/// always reaches the plate; a burnt step makes a burnt dish, which still plates.
public enum CookMachine: Machine {
  public struct Book: Equatable, Sendable {
    public let owned: Set<Appliance>
    /// A partner to send to; without one a dish can only be kept.
    public let partner: Bool

    public init(owned: Set<Appliance>, partner: Bool) {
      self.owned = owned
      self.partner = partner
    }

    public func canCook(_ recipe: Recipe) -> Bool { recipe.canCook(with: owned) }
  }

  public struct Cooking: Equatable, Sendable {
    public let book: Book
    public let recipe: Recipe
    public internal(set) var results: [StepResult] = []

    public var stepIndex: Int { results.count }
    public var step: RecipeStep { recipe.steps[min(stepIndex, recipe.steps.count - 1)] }

    /// How a food looks now: what the last step done on it made of it, raw before any.
    public func state(of food: Food) -> FoodState {
      var state = FoodState.raw
      for (step, result) in zip(recipe.steps, results) where step.foods.contains(food) {
        if state == .burnt { break }
        state = result.burnt ? .burnt : step.technique.result
      }
      return state
    }
  }

  public struct Plated: Equatable, Sendable {
    public let book: Book
    public let dish: Dish
    /// The last send did not reach the room; Send shows again.
    public internal(set) var sendFailed = false
  }

  public enum Feel: Equatable, Sendable {
    case stepDone, burnt, plated, sent
  }

  public enum State: Equatable, Sendable {
    case closed
    case book(Book)
    case cooking(Cooking)
    case plated(Plated)
    case sending(Plated)
    case sent(Plated)
    case kept(Plated)
  }

  public enum Event: Equatable, Sendable {
    case opened(Book)
    /// The pair bought or lost an appliance while the book is open.
    case owned(Set<Appliance>)
    case picked(Recipe)
    case stepDone(StepResult)
    case send
    case keep
    case sent
    case sendFailed
    /// Back to the book for another recipe.
    case again
    case left
  }

  public enum Output: Equatable, Sendable {
    /// Start the minigame of this step.
    case play(RecipeStep, index: Int)
    case serve(Dish)
    /// Try the served dish again: it is already queued on the table, so it is not served twice.
    case resend
    case keep(Dish)
    /// Journal the finished dish as a played game.
    case journal(Dish)
    case felt(Feel)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .closed:
      guard case .opened(let book) = event else { return (state, []) }
      return (.book(book), [])
    case .book(let book):
      return inBook(book, event)
    case .cooking(let cooking):
      return whileCooking(cooking, event)
    case .plated(let plated):
      return onPlate(plated, event)
    case .sending(let plated):
      return whileSending(plated, event)
    case .sent(let plated), .kept(let plated):
      return afterwards(state, plated, event)
    }
  }

  private static func inBook(_ book: Book, _ event: Event) -> (State, [Output]) {
    switch event {
    case .picked(let recipe):
      guard book.canCook(recipe), let first = recipe.steps.first else { return (.book(book), []) }
      return (.cooking(Cooking(book: book, recipe: recipe)), [.play(first, index: 0)])
    case .owned(let owned):
      return (.book(Book(owned: owned, partner: book.partner)), [])
    case .left:
      return (.closed, [])
    case .opened, .stepDone, .send, .keep, .sent, .sendFailed, .again:
      return (.book(book), [])
    }
  }

  private static func whileCooking(_ before: Cooking, _ event: Event) -> (State, [Output]) {
    var cooking = before
    switch event {
    case .stepDone(let result):
      cooking.results.append(result)
      let feel: Feel = result.burnt ? .burnt : .stepDone
      guard cooking.stepIndex >= cooking.recipe.steps.count else {
        return (.cooking(cooking), [.felt(feel), .play(cooking.step, index: cooking.stepIndex)])
      }
      let dish = plate(cooking)
      return (.plated(Plated(book: cooking.book, dish: dish)), [.felt(.plated), .journal(dish)])
    case .left:
      return (.closed, [])
    case .opened, .owned, .picked, .send, .keep, .sent, .sendFailed, .again:
      return (.cooking(cooking), [])
    }
  }

  private static func plate(_ cooking: Cooking) -> Dish {
    let results = cooking.results
    let garnish = results.last?.garnish ?? Garnish.none
    return Dish(
      recipe: cooking.recipe, stars: Dish.stars(for: results.map(\.score)),
      burnt: results.contains(where: \.burnt), garnish: garnish)
  }

  private static func onPlate(_ plated: Plated, _ event: Event) -> (State, [Output]) {
    switch event {
    case .send:
      guard plated.book.partner else { return (.plated(plated), []) }
      var sending = plated
      sending.sendFailed = false
      // A dish that could not go is still queued on the table: try it again, never serve it twice.
      return (.sending(sending), [plated.sendFailed ? .resend : .serve(plated.dish)])
    case .keep:
      // A queued dish goes once the room answers, so it can no longer be kept instead.
      guard !plated.sendFailed else { return (.plated(plated), []) }
      return (.kept(plated), [.keep(plated.dish)])
    case .sent:
      // The queued dish reached the room while the plate showed the failure.
      guard plated.sendFailed else { return (.plated(plated), []) }
      return (.sent(plated), [.felt(.sent)])
    case .again:
      return (.book(plated.book), [])
    case .left:
      return (.closed, [])
    case .opened, .owned, .picked, .stepDone, .sendFailed:
      return (.plated(plated), [])
    }
  }

  private static func whileSending(_ plated: Plated, _ event: Event) -> (State, [Output]) {
    switch event {
    case .sent:
      return (.sent(plated), [.felt(.sent)])
    case .sendFailed:
      var failed = plated
      failed.sendFailed = true
      return (.plated(failed), [])
    case .left:
      return (.closed, [])
    case .opened, .owned, .picked, .stepDone, .send, .keep, .again:
      return (.sending(plated), [])
    }
  }

  private static func afterwards(_ state: State, _ plated: Plated, _ event: Event) -> (
    State, [Output]
  ) {
    switch event {
    case .again:
      return (.book(plated.book), [])
    case .left:
      return (.closed, [])
    case .opened, .owned, .picked, .stepDone, .send, .keep, .sent, .sendFailed:
      return (state, [])
    }
  }
}
