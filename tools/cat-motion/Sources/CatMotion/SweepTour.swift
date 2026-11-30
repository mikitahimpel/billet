import DecorInterface
import Foundation
import Pet

/// Everything the brain can have her do in a room, as one walk round it: from her bed every way between two of
/// her places once (every ordered pair, in a circuit that starts and ends in her bed), and at each place, the
/// first time she gets there, each rest pose she may take there and each move she makes on the spot.
struct SweepTour {
  enum Step {
    case go(from: NookiSpot, to: NookiSpot)
    case settle(NookiRestPose, at: NookiSpot)
    case act(NookiAct, at: NookiSpot)

    var label: String {
      switch self {
      case .go(let from, let to): "\(from) → \(to)"
      case .settle(let pose, let at): "at \(at): \(pose)"
      case .act(let act, let at): "at \(at): \(act)"
      }
    }
  }

  /// Her moves on the spot that move her whole body (NookiCatScript.act): the hop the brain calls a pounce, the
  /// spin after her tail, paw pats and the crouch before a pounce.
  static let acts: [NookiAct] = [.pounce, .spin, .pats, .crouch]

  let steps: [Step]

  init(spots: Set<NookiSpot>) {
    let places = [NookiSpot.home] + spots.subtracting([.home]).sorted { $0.rawValue < $1.rawValue }
    var steps: [Step] = []
    var visited = Set<NookiSpot>()
    func stay(at spot: NookiSpot) {
      guard visited.insert(spot).inserted else { return }
      if NookiCatScript.beds.contains(spot) {
        for pose in [NookiRestPose.loaf, .sleep, .sit] { steps.append(.settle(pose, at: spot)) }
      }
      for act in Self.acts { steps.append(.act(act, at: spot)) }
    }
    stay(at: .home)
    var here = NookiSpot.home
    for next in Self.circuit(places).dropFirst() {
      steps.append(.go(from: here, to: next))
      here = next
      stay(at: next)
    }
    self.steps = steps
  }

  /// A circuit through every ordered pair of `places` once, from the first back to it (Hierholzer).
  static func circuit(_ places: [NookiSpot]) -> [NookiSpot] {
    guard places.count > 1 else { return places }
    var unused = Dictionary(uniqueKeysWithValues: places.map { from in (from, places.filter { $0 != from }) })
    var stack = [places[0]]
    var circuit: [NookiSpot] = []
    while let top = stack.last {
      if var out = unused[top], !out.isEmpty {
        let next = out.removeFirst()
        unused[top] = out
        stack.append(next)
      } else {
        circuit.append(stack.removeLast())
      }
    }
    return circuit.reversed()
  }
}
