import BilletKit
import KitchenInterface

/// Plate: the ticket names the parts in order; drag each onto the plate. A part out of turn slides
/// back off it. Once all are on, one garnish finishes the dish.
public enum PlateMachine: Machine {
  public struct Plate: Equatable, Sendable {
    public let ticket: [Food]
    public internal(set) var placed = 0
    public internal(set) var mistakes = 0

    public var next: Food? { placed < ticket.count ? ticket[placed] : nil }

    func result(_ garnish: Garnish) -> StepResult {
      StepResult(
        score: max(100 - mistakes * PlateMachine.mistakeCost, PlateMachine.floor), garnish: garnish)
    }
  }

  public enum State: Equatable, Sendable {
    case placing(Plate)
    case garnishing(Plate)
    case done(Plate, StepResult)
  }

  public enum Event: Equatable, Sendable {
    case placed(Food)
    case garnished(Garnish)
  }

  public enum Output: Equatable, Sendable {
    case accepted(Food)
    case refused(Food)
    case finished(StepResult)
  }

  static let mistakeCost = 20
  static let floor = 40

  public static func start(_ ticket: [Food]) -> State {
    ticket.isEmpty ? .garnishing(Plate(ticket: [])) : .placing(Plate(ticket: ticket))
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch state {
    case .placing(var plate):
      switch event {
      case .placed(let food):
        guard food == plate.next else {
          plate.mistakes += 1
          return (.placing(plate), [.refused(food)])
        }
        plate.placed += 1
        let next: State = plate.next == nil ? .garnishing(plate) : .placing(plate)
        return (next, [.accepted(food)])
      case .garnished:
        return (state, [])
      }
    case .garnishing(let plate):
      switch event {
      case .garnished(let garnish):
        let result = plate.result(garnish)
        return (.done(plate, result), [.finished(result)])
      case .placed:
        return (state, [])
      }
    case .done:
      return (state, [])
    }
  }
}
