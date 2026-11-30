import DecorInterface
import Foundation

/// A room for the sweep: a name to find it by and how its pieces stand.
struct SweepLayout {
  let name: String
  let layout: DecorLayout
}

/// The rooms the sweep plays, the same every run: the room as it comes; each floor piece, the room's own and the
/// shop's, stood elsewhere and turned; and rooms with several pieces rearranged at random from a fixed seed.
enum SweepLayouts {
  struct Size {
    /// Places tried for each piece the cat uses (a seat, a bed, a post, the tree) and each of the room's own.
    let perUsedPiece: Int
    /// Places tried for each other shop piece, which only stands in her way.
    let perOtherPiece: Int
    let rearranged: Int

    static let full = Size(perUsedPiece: 3, perOtherPiece: 1, rearranged: 12)
    static let quick = Size(perUsedPiece: 1, perOtherPiece: 0, rearranged: 2)
  }

  static func all(_ size: Size) -> [SweepLayout] {
    let fresh = DecorLayout()
    var layouts = [SweepLayout(name: "as it comes", layout: fresh)]
    for item in floorPieces {
      let count = item.isBase || item.cat != nil ? size.perUsedPiece : size.perOtherPiece
      for placement in places(for: item, count: count, in: fresh) {
        layouts.append(SweepLayout(name: describe([placement]), layout: fresh.putting(placement)))
      }
    }
    var random = Lcg(state: 7)
    var made = 0
    while made < size.rearranged {
      var layout = fresh
      var moved: [Placement] = []
      for _ in 0..<Int.random(in: 1...5, using: &random) {
        guard let item = floorPieces.randomElement(using: &random) else { continue }
        let placement = Placement(
          item: item.id, surface: .floor, u: Int.random(in: -9...9, using: &random),
          v: Int.random(in: -9...9, using: &random), eighthTurns: Int.random(in: 0..<8, using: &random))
        guard layout.verdict(placement) == .fits else { continue }
        layout = layout.putting(placement)
        moved.append(placement)
      }
      guard !moved.isEmpty else { continue }
      made += 1
      layouts.append(SweepLayout(name: "rearranged \(made): " + describe(moved), layout: layout))
    }
    return layouts
  }

  /// Every piece that stands on the Home room's floor, the room's own first, then the shop's by name.
  static let floorPieces: [DecorItem] = DecorItem.all.filter {
    $0.mount == .floor && ($0.base == nil || $0.base?.space == .living)
  }.sorted { ($0.isBase ? 0 : 1, $0.id) < ($1.isBase ? 0 : 1, $1.id) }

  /// `count` places `item` fits in the room as it comes, picked by a seed of the piece's own: one unturned
  /// elsewhere, one a quarter or half turn, one at 45 degrees, then any.
  private static func places(for item: DecorItem, count: Int, in layout: DecorLayout) -> [Placement] {
    guard count > 0 else { return [] }
    let own = layout.placement(of: item.id)
    var fits: [Placement] = []
    for u in -Occupancy.reach...Occupancy.reach {
      for v in -Occupancy.reach...Occupancy.reach {
        for turn in 0..<8 {
          let placement = Placement(item: item.id, surface: .floor, u: u, v: v, eighthTurns: turn)
          guard placement != own, layout.verdict(placement) == .fits else { continue }
          fits.append(placement)
        }
      }
    }
    var random = Lcg(state: fnv(item.id))
    let kinds: [(Placement) -> Bool] = [
      { $0.eighthTurns == 0 }, { $0.eighthTurns != 0 && !$0.isDiagonal }, { $0.isDiagonal },
    ]
    var picked: [Placement] = []
    for kind in kinds where picked.count < count {
      if let one = fits.filter(kind).randomElement(using: &random) { picked.append(one) }
    }
    while picked.count < count, let one = fits.filter({ !picked.contains($0) }).randomElement(using: &random) {
      picked.append(one)
    }
    return picked
  }

  static func describe(_ placements: [Placement]) -> String {
    placements.map { "\($0.item) at \($0.u),\($0.v) turned \($0.eighthTurns * 45)°" }.joined(separator: "; ")
  }

  /// CatWaysTests' generator, so a seed names the same rooms there and here.
  struct Lcg: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return state
    }
  }

  private static func fnv(_ text: String) -> UInt64 {
    text.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
  }
}
