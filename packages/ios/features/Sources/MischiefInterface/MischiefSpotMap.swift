/// How near a look is to the mouse.
public enum Warmth: Int, Comparable, Sendable {
  case cold
  case cool
  case warm
  case hot

  public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Where the spots are on each room's floor, in the room's own metres, as the room tells it. Spot ids are unique
/// across the rooms, so one map holds both.
public struct MischiefSpotMap: Equatable, Sendable {
  public struct Point: Equatable, Sendable {
    public var x: Double
    /// Height above the floor: the cat tree's top, the sill.
    public var y: Double
    public var z: Double

    public init(x: Double, y: Double = 0, z: Double) {
      self.x = x
      self.y = y
      self.z = z
    }
  }

  /// Floor distances in the room's metres (a floor is about one wide) under which a look reads as that warm. A first
  /// guess, to tune on real play.
  public static let hotWithin = 0.25
  public static let warmWithin = 0.5
  public static let coolWithin = 0.8

  public var points: [MischiefSpot: Point]

  public init(_ points: [MischiefSpot: Point] = [:]) {
    self.points = points
  }

  /// The spots a mouse can be hidden at in `room`, in the order the picker shows them.
  public func spots(in room: MischiefRoom) -> [MischiefSpot] {
    MischiefSpot.allCases.filter { $0.room == room && points[$0] != nil }
  }

  /// A look at `guess` while the mouse is at `target`. A spot the room does not know reads as cool; one in the other
  /// room as cold.
  public func warmth(guess: MischiefSpot, target: MischiefSpot) -> Warmth {
    guard guess.room == target.room else { return .cold }
    guard let a = points[guess], let b = points[target] else { return .cool }
    let distance = ((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)).squareRoot()
    switch distance {
    case ..<Self.hotWithin: return .hot
    case ..<Self.warmWithin: return .warm
    case ..<Self.coolWithin: return .cool
    default: return .cold
    }
  }
}
