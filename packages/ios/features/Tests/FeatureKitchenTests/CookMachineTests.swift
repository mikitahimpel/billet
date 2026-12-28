import KitchenInterface
import Testing

@testable import FeatureKitchen

private let together = CookMachine.Book(owned: [.stove], partner: true)
private let alone = CookMachine.Book(owned: [], partner: false)

private func cook(_ recipe: Recipe, book: CookMachine.Book, results: [StepResult])
  -> CookMachine.State
{
  var state = CookMachine.transition(.book(book), .picked(recipe)).0
  for result in results { state = CookMachine.transition(state, .stepDone(result)).0 }
  return state
}

@Suite struct CookMachineTests {
  @Test func openingShowsTheBook() {
    #expect(CookMachine.transition(.closed, .opened(together)) == (.book(together), []))
    #expect(CookMachine.transition(.closed, .picked(.salad)) == (.closed, []))
  }

  @Test func pickingARecipePlaysItsFirstStep() {
    let (state, outputs) = CookMachine.transition(.book(together), .picked(.pancakes))
    #expect(outputs == [.play(RecipeStep(.whisk, [.batter]), index: 0)])
    guard case .cooking(let cooking) = state else {
      Issue.record("not cooking")
      return
    }
    #expect(cooking.recipe == .pancakes)
  }

  @Test func aRecipeWithoutItsApplianceCannotBePicked() {
    #expect(CookMachine.transition(.book(together), .picked(.cookies)) == (.book(together), []))
    #expect(CookMachine.transition(.book(alone), .picked(.pancakes)) == (.book(alone), []))
  }

  @Test func buyingAnApplianceWhileTheBookIsOpenUnlocksIt() {
    let (state, _) = CookMachine.transition(.book(alone), .owned([.oven]))
    #expect(state == .book(CookMachine.Book(owned: [.oven], partner: false)))
    #expect(CookMachine.transition(state, .picked(.cookies)).1.count == 1)
  }

  @Test func eachStepLeadsToTheNextThenThePlate() {
    let first = cook(.eggOnToast, book: together, results: [])
    let (second, outputs) = CookMachine.transition(first, .stepDone(StepResult(score: 90)))
    #expect(outputs == [.felt(.stepDone), .play(RecipeStep(.plate, [.bread, .egg]), index: 1)])
    let (plated, done) = CookMachine.transition(
      second, .stepDone(StepResult(score: 70, garnish: .herb)))
    let dish = Dish(recipe: .eggOnToast, stars: 3, burnt: false, garnish: .herb)
    #expect(done == [.felt(.plated), .journal(dish)])
    #expect(plated == .plated(CookMachine.Plated(book: together, dish: dish)))
  }

  @Test func aBurntStepMakesABurntDishThatStillPlates() {
    let state = cook(.pancakes, book: together, results: [StepResult(score: 90)])
    let (burnt, outputs) = CookMachine.transition(state, .stepDone(.burntFood))
    #expect(outputs.first == .felt(.burnt))
    guard case .cooking(let cooking) = burnt else {
      Issue.record("not cooking")
      return
    }
    #expect(cooking.state(of: .batter) == .burnt)
    #expect(cooking.state(of: .strawberry) == .raw)
    let (plated, _) = CookMachine.transition(
      burnt, .stepDone(StepResult(score: 100, garnish: .heart)))
    guard case .plated(let done) = plated else {
      Issue.record("not plated")
      return
    }
    #expect(done.dish.burnt)
    #expect(done.dish.stars == 2)
  }

  @Test func foodsMoveFromRawToChoppedToCooked() {
    let state = cook(.soup, book: together, results: [StepResult(score: 80)])
    guard case .cooking(let cooking) = state else {
      Issue.record("not cooking")
      return
    }
    #expect(cooking.state(of: .tomato) == .chopped)
    #expect(cooking.state(of: .carrot) == .raw)
    let stirred = cook(
      .soup, book: together, results: Array(repeating: StepResult(score: 80), count: 3))
    guard case .cooking(let later) = stirred else {
      Issue.record("not cooking")
      return
    }
    #expect(later.state(of: .carrot) == .cooked)
  }

  @Test func eventsThatDoNotBelongWhileCookingAreIgnored() {
    let state = cook(.salad, book: together, results: [])
    for event in [
      CookMachine.Event.send, .keep, .sent, .sendFailed, .again, .picked(.fruitCup), .owned([]),
    ] {
      #expect(CookMachine.transition(state, event) == (state, []))
    }
    #expect(CookMachine.transition(state, .left) == (.closed, []))
  }

  @Test func sendingServesTheDishAndArrives() {
    let plated = cook(
      .eggOnToast, book: together,
      results: [StepResult(score: 90), StepResult(score: 90, garnish: Garnish.none)])
    guard case .plated(let done) = plated else {
      Issue.record("not plated")
      return
    }
    let (sending, outputs) = CookMachine.transition(plated, .send)
    #expect(outputs == [.serve(done.dish)])
    #expect(CookMachine.transition(sending, .send) == (sending, []))
    #expect(CookMachine.transition(sending, .sent) == (.sent(done), [.felt(.sent)]))
  }

  @Test func aFailedSendGoesBackToThePlateWithTheFailureShown() {
    let plated = cook(
      .eggOnToast, book: together,
      results: [StepResult(score: 90), StepResult(score: 90, garnish: Garnish.none)])
    let (sending, _) = CookMachine.transition(plated, .send)
    let (failed, _) = CookMachine.transition(sending, .sendFailed)
    guard case .plated(let back) = failed else {
      Issue.record("not plated")
      return
    }
    #expect(back.sendFailed)
    // The dish waits on the table: a retry resends it, never serves it twice, and it can't be kept.
    #expect(CookMachine.transition(failed, .keep) == (failed, []))
    let (again, outputs) = CookMachine.transition(failed, .send)
    #expect(outputs == [.resend])
    guard case .sending(let retry) = again else {
      Issue.record("not sending")
      return
    }
    #expect(!retry.sendFailed)
  }

  @Test func aDishThatWaitedArrivesWhileThePlateShowsTheFailure() {
    let plated = cook(
      .eggOnToast, book: together,
      results: [StepResult(score: 90), StepResult(score: 90, garnish: Garnish.none)])
    let (sending, _) = CookMachine.transition(plated, .send)
    let (failed, _) = CookMachine.transition(sending, .sendFailed)
    guard case .plated(let back) = failed else {
      Issue.record("not plated")
      return
    }
    #expect(CookMachine.transition(failed, .sent) == (.sent(back), [.felt(.sent)]))
    // A plate that never failed takes no stray `.sent`.
    #expect(CookMachine.transition(plated, .sent) == (plated, []))
  }

  @Test func withoutAPartnerADishCanOnlyBeKept() {
    let plated = cook(
      .salad, book: alone,
      results: [
        StepResult(score: 50), StepResult(score: 50), StepResult(score: 50, garnish: Garnish.none),
      ])
    #expect(CookMachine.transition(plated, .send) == (plated, []))
    guard case .plated(let done) = plated else {
      Issue.record("not plated")
      return
    }
    #expect(CookMachine.transition(plated, .keep) == (.kept(done), [.keep(done.dish)]))
  }

  @Test func afterwardsAgainReturnsToTheBook() {
    let plated = cook(
      .salad, book: alone,
      results: [
        StepResult(score: 50), StepResult(score: 50), StepResult(score: 50, garnish: Garnish.none),
      ])
    let (kept, _) = CookMachine.transition(plated, .keep)
    #expect(CookMachine.transition(kept, .again) == (.book(alone), []))
    #expect(CookMachine.transition(kept, .send) == (kept, []))
    #expect(CookMachine.transition(kept, .left) == (.closed, []))
  }
}
