import BilletKit

/// `SeededRandom` with a shuffle of its own: the standard library's may change between Swift
/// versions, and two phones on different builds must still make the same puzzle.
struct SeededGenerator {
  private var base: SeededRandom

  init(seed: UInt64) { base = SeededRandom(seed: seed) }

  mutating func next() -> UInt64 { base.next() }

  /// A number below `bound`. The bias of a plain remainder is under one in 10^17 here.
  mutating func below(_ bound: Int) -> Int { Int(next() % UInt64(bound)) }

  /// Fisher and Yates, from the back.
  mutating func shuffled<T>(_ items: [T]) -> [T] {
    var items = items
    for index in stride(from: items.count - 1, to: 0, by: -1) {
      items.swapAt(index, below(index + 1))
    }
    return items
  }
}
