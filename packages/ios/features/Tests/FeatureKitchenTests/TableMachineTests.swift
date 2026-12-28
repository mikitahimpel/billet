import KitchenInterface
import PuzzlesInterface
import Testing

@testable import FeatureKitchen

private let ada = TableMachine.Seat(me: "ada", salt: "s1")
private let away = TableMachine.Away(seat: ada)
private let pancakes = Dish(recipe: .pancakes, stars: 3, burnt: false, garnish: .heart)
private let salad = Dish(recipe: .salad, stars: 2, burnt: false, garnish: .none)

private func move(_ n: Int, by: String, _ kind: PuzzleMove.Kind, _ args: [Int] = []) -> PuzzleMove {
  PuzzleMove(id: "\(by)-\(n)", n: n, by: by, kind: kind, args: args)
}

private func round(_ moves: [PuzzleMove], id: String = TableMachine.firstRound) -> PuzzleRound {
  PuzzleRound(game: .kitchen, id: id, moves: moves)
}

private func table(_ round: PuzzleRound?) -> TableMachine.State {
  TableMachine.transition(.loading(away), .fetched(round)).0
}

@Suite struct TableMachineTests {
  @Test func openingFetchesTheTable() {
    #expect(TableMachine.transition(.closed, .opened(ada)) == (.loading(away), [.fetch]))
    #expect(TableMachine.transition(.closed, .serve(salad)) == (.closed, []))
  }

  @Test func anUnreachableRoomWaitsAndFetchesWhenBack() {
    let (offline, _) = TableMachine.transition(.loading(away), .fetchFailed)
    #expect(offline == .offline(away))
    #expect(TableMachine.transition(offline, .online) == (offline, [.fetch]))
    #expect(TableMachine.transition(offline, .kept(round([]))) == (offline, []))
    #expect(TableMachine.transition(offline, .sendFailed) == (offline, []))
  }

  @Test func aDishServedWhileAwayIsQueuedAndStalls() {
    let (offline, _) = TableMachine.transition(.loading(away), .fetchFailed)
    let (queued, outputs) = TableMachine.transition(offline, .serve(salad))
    #expect(outputs == [.stalled])
    guard case .offline(let waiting) = queued else {
      Issue.record("not offline")
      return
    }
    #expect(waiting.queued == [.serve(salad)])
    let (tasting, none) = TableMachine.transition(queued, .taste(n: 2, .yum))
    #expect(none.isEmpty)
    guard case .offline(let both) = tasting else {
      Issue.record("not offline")
      return
    }
    #expect(both.queued == [.serve(salad), .taste(n: 2, .yum)])
  }

  @Test func whatWaitedGoesOnceTheTableOpens() {
    let (loading, _) = TableMachine.transition(.loading(away), .serve(salad))
    let started = round([move(1, by: "bo", .start), move(2, by: "bo", .place, pancakes.args)])
    let (opened, outputs) = TableMachine.transition(loading, .fetched(started))
    guard case .send(_, let place, true) = outputs.first else {
      Issue.record("the queued dish was not sent")
      return
    }
    #expect(place.kind == .place)
    #expect(place.args == salad.args)
    guard case .table(let table) = opened else {
      Issue.record("no table")
      return
    }
    #expect(table.mine.map(\.dish) == [salad])
  }

  @Test func aTasteQueuedBeforeTheTableLoadedGoesWhenItDoes() {
    let (loading, _) = TableMachine.transition(.loading(away), .taste(n: 2, .heart))
    let served = round([move(1, by: "bo", .start), move(2, by: "bo", .place, pancakes.args)])
    let (_, outputs) = TableMachine.transition(loading, .fetched(served))
    guard case .send(_, let taste, false) = outputs.first else {
      Issue.record("the queued taste was not sent")
      return
    }
    #expect(taste.args == [2, DishReaction.heart.rawValue])
  }

  @Test func theRoomKeepingADishTellsTheCookItIsDelivered() {
    let state = table(round([move(1, by: "bo", .start)]))
    let (serving, sent) = TableMachine.transition(state, .serve(salad))
    guard case .send(_, let place, _) = sent.first else {
      Issue.record("no send")
      return
    }
    let kept = PuzzleMove(id: place.id, n: 2, by: place.by, kind: .place, args: place.args)
    let (_, outputs) = TableMachine.transition(
      serving, .kept(round([move(1, by: "bo", .start), kept])))
    #expect(outputs == [.delivered(salad)])
  }

  @Test func aFailedServeStallsAndAFailedTasteDoesNot() {
    let state = table(round([move(1, by: "bo", .start), move(2, by: "bo", .place, pancakes.args)]))
    let (serving, _) = TableMachine.transition(state, .serve(salad))
    #expect(TableMachine.transition(serving, .sendFailed).1 == [.stalled])
    let (tasting, _) = TableMachine.transition(state, .taste(n: 2, .yum))
    #expect(TableMachine.transition(tasting, .sendFailed).1.isEmpty)
  }

  @Test func theFirstDishStartsTheTableThenIsServedWithAPush() {
    var state = table(nil)
    let (serving, outputs) = TableMachine.transition(state, .serve(salad))
    guard case .send(let id, let start, let handsOver) = outputs.first else {
      Issue.record("no send")
      return
    }
    #expect(id == "table-1")
    #expect(start.kind == .start)
    #expect(!handsOver)
    #expect(outputs.count == 1)
    state = serving
    // The room keeps the start; the dish goes next, asking for the push.
    let keptStart = PuzzleMove(id: start.id, n: 1, by: start.by, kind: .start)
    let (after, next) = TableMachine.transition(state, .kept(round([keptStart])))
    guard case .send(_, let place, let push) = next.first else {
      Issue.record("no place")
      return
    }
    #expect(place.kind == .place)
    #expect(place.args == salad.args)
    #expect(push)
    guard case .table(let held) = after else {
      Issue.record("no table")
      return
    }
    #expect(held.mine.map(\.dish) == [salad])
    #expect(held.waiting.isEmpty)
  }

  @Test func aStartedTableServesWithoutAnotherStart() {
    let state = table(round([move(1, by: "bo", .start)]))
    let (_, outputs) = TableMachine.transition(state, .serve(pancakes))
    #expect(outputs.count == 1)
    guard case .send(_, let place, true) = outputs.first else {
      Issue.record("no push send")
      return
    }
    #expect(place.kind == .place)
  }

  @Test func aDishFromThePartnerWaitsUntilTasted() {
    let served = round([move(1, by: "bo", .start), move(2, by: "bo", .place, pancakes.args)])
    let state = table(served)
    guard case .table(let held) = state else {
      Issue.record("no table")
      return
    }
    #expect(held.waiting.map(\.dish) == [pancakes])
    let (tasting, outputs) = TableMachine.transition(state, .taste(n: 2, .heart))
    guard case .send(_, let taste, false) = outputs.first else {
      Issue.record("no taste send")
      return
    }
    #expect(taste.kind == .set)
    #expect(taste.args == [2, DishReaction.heart.rawValue])
    guard case .table(let after) = tasting else {
      Issue.record("no table")
      return
    }
    #expect(after.waiting.isEmpty)
    #expect(after.tasted.first?.reaction == .heart)
  }

  @Test func tastingOnesOwnDishOrAnUnknownOneDoesNothing() {
    let state = table(round([move(1, by: "ada", .start), move(2, by: "ada", .place, salad.args)]))
    #expect(TableMachine.transition(state, .taste(n: 2, .yum)) == (state, []))
    #expect(TableMachine.transition(state, .taste(n: 9, .yum)) == (state, []))
  }

  @Test func aRelayedDishArrives() {
    let state = table(round([move(1, by: "bo", .start)]))
    let (after, outputs) = TableMachine.transition(
      state, .relayed(round: "table-1", move(2, by: "bo", .place, pancakes.args)))
    #expect(outputs == [.arrived(pancakes)])
    guard case .table(let held) = after else {
      Issue.record("no table")
      return
    }
    #expect(held.waiting.count == 1)
  }

  @Test func aRelayedMoveThatSkipsOneFetchesTheRound() {
    let state = table(round([move(1, by: "bo", .start)]))
    let (after, outputs) = TableMachine.transition(
      state, .relayed(round: "table-1", move(5, by: "bo", .place, salad.args)))
    #expect(outputs == [.fetch])
    #expect(after == state)
    #expect(
      TableMachine.transition(state, .relayed(round: "table-2", move(1, by: "bo", .start))).1 == [
        .fetch
      ])
  }

  @Test func theirReactionToMyDishShowsAndMineOnTheirsIsIgnored() {
    let moves = [
      move(1, by: "ada", .start), move(2, by: "ada", .place, salad.args),
      move(3, by: "bo", .set, [2, 2]),
      move(4, by: "ada", .set, [2, 0]),
    ]
    guard case .table(let held) = table(round(moves)) else {
      Issue.record("no table")
      return
    }
    #expect(held.mine.first?.reaction == .haha)
  }

  @Test func aDishOfAnUnknownRecipeIsLeftOut() {
    guard
      case .table(let held) = table(
        round([move(1, by: "bo", .start), move(2, by: "bo", .place, [77, 3, 0, 0])]))
    else {
      Issue.record("no table")
      return
    }
    #expect(held.dishes.isEmpty)
  }

  @Test func aFullTableMovesOnToTheNextRound() {
    #expect(TableMachine.nextRound(after: "table-1") == "table-2")
    #expect(TableMachine.nextRound(after: "table-9") == "table-10")
    var moves = [move(1, by: "bo", .start)]
    moves += (2...TableMachine.fullAt).map { move($0, by: "bo", .place, salad.args) }
    let (_, outputs) = TableMachine.transition(table(round(moves)), .serve(pancakes))
    guard case .send(let id, let start, _) = outputs.first else {
      Issue.record("no send")
      return
    }
    #expect(id == "table-2")
    #expect(start.kind == .start)
  }

  @Test func aFailedSendWaitsAndGoesOutWhenOnline() {
    let state = table(round([move(1, by: "bo", .start)]))
    let (serving, _) = TableMachine.transition(state, .serve(salad))
    let (failed, stalled) = TableMachine.transition(serving, .sendFailed)
    #expect(stalled == [.stalled])
    let (_, outputs) = TableMachine.transition(failed, .online)
    #expect(outputs.count == 2)
    #expect(outputs.last == .fetch)
  }

  @Test func leavingCloses() {
    #expect(TableMachine.transition(table(nil), .left) == (.closed, []))
    #expect(TableMachine.transition(.loading(away), .left) == (.closed, []))
  }
}
