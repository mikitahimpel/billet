/// How big a lock is: more dials and more symbols make a longer talk, not a different rule.
public enum KeysLevel: String, CaseIterable, Sendable {
  case gentle
  case steady
  case tricky

  public var dials: Int {
    switch self {
    case .gentle: 3
    case .steady: 4
    case .tricky: 5
    }
  }

  public var symbols: Int {
    switch self {
    case .gentle: 5
    case .steady: 6
    case .tricky: 6
    }
  }

  /// The letter in a round id.
  var code: String {
    switch self {
    case .gentle: "g"
    case .steady: "s"
    case .tricky: "t"
    }
  }

  init?(code: Substring) {
    guard let level = Self.allCases.first(where: { $0.code == code }) else { return nil }
    self = level
  }
}

/// The six pictures a dial turns through. A lock of five symbols uses the first five.
public enum KeySymbol: Int, CaseIterable, Sendable {
  case moon
  case leaf
  case star
  case key
  case drop
  case heart

  public var name: String {
    switch self {
    case .moon: "moon"
    case .leaf: "leaf"
    case .star: "star"
    case .key: "key"
    case .drop: "drop"
    case .heart: "heart"
    }
  }

  var plural: String { name + "s" }
}

/// Whose clues: the partner who opened the round holds the first half.
public enum KeysHalf: Equatable, Sendable {
  case first
  case second
}

/// One clue about the code. Clues say where things are and how many there are, never how many
/// dials are right: a wrong try teaches nothing on its own.
public enum KeysClue: Equatable, Hashable, Sendable {
  /// Dial `dial` does not show `symbol`.
  case isNot(dial: Int, symbol: Int)
  /// Dial `dial` shows `a` or `b`.
  case isEither(dial: Int, a: Int, b: Int)
  /// Exactly `count` dials show `symbol`.
  case count(symbol: Int, count: Int)
  /// The two dials show the same symbol.
  case same(Int, Int)
  /// The two dials show different symbols.
  case differ(Int, Int)

  public func holds(_ code: [Int]) -> Bool {
    switch self {
    case .isNot(let dial, let symbol): code[dial] != symbol
    case .isEither(let dial, let a, let b): code[dial] == a || code[dial] == b
    case .count(let symbol, let count): code.filter { $0 == symbol }.count == count
    case .same(let one, let other): code[one] == code[other]
    case .differ(let one, let other): code[one] != code[other]
    }
  }

  /// The clue as the screen says it. Dials are counted from 1, left to right.
  public var sentence: String {
    switch self {
    case .isNot(let dial, let symbol):
      "Dial \(dial + 1) is not a \(Self.name(symbol))."
    case .isEither(let dial, let a, let b):
      "Dial \(dial + 1) is a \(Self.name(a)) or a \(Self.name(b))."
    case .count(let symbol, 0):
      "There is no \(Self.name(symbol))."
    case .count(let symbol, 1):
      "There is exactly one \(Self.name(symbol))."
    case .count(let symbol, let count):
      "There are exactly \(count) \(Self.plural(symbol))."
    case .same(let one, let other):
      "Dials \(one + 1) and \(other + 1) match."
    case .differ(let one, let other):
      "Dials \(one + 1) and \(other + 1) are different."
    }
  }

  private static func name(_ symbol: Int) -> String {
    KeySymbol(rawValue: symbol)?.name ?? "?"
  }

  private static func plural(_ symbol: Int) -> String {
    KeySymbol(rawValue: symbol)?.plural ?? "?"
  }
}

/// A lock made the same way on both phones from a seed and a level: one code, and two halves of
/// clues. Both halves together allow exactly that code; either half alone allows at least
/// `KeysLock.fewestAlone` codes, so neither partner can open it without the other's clues.
public struct KeysLock: Equatable, Sendable {
  /// Codes one half must still allow. Six keeps a half from all but naming the code.
  static let fewestAlone = 6
  /// Clues one half may hold at most: more is a list to read, not a lock to talk about.
  static let mostPerHalf = 5

  public let seed: UInt64
  public let level: KeysLevel
  public let code: [Int]
  public let first: [KeysClue]
  public let second: [KeysClue]

  public func clues(_ half: KeysHalf) -> [KeysClue] {
    switch half {
    case .first: first
    case .second: second
    }
  }

  public var roundID: String { Self.roundID(seed: seed, level: level) }

  public static func roundID(seed: UInt64, level: KeysLevel) -> String {
    let hex = String(seed, radix: 16)
    return "k-\(level.code)-\(String(repeating: "0", count: 16 - hex.count))\(hex)"
  }

  public static func parse(roundID: String) -> (seed: UInt64, level: KeysLevel)? {
    let parts = roundID.split(separator: "-")
    guard parts.count == 3, parts[0] == "k", parts[2].count == 16,
      let level = KeysLevel(code: parts[1]), let seed = UInt64(parts[2], radix: 16)
    else { return nil }
    return (seed, level)
  }

  /// Tries codes from the seed until one gives two fair halves. Every attempt draws from the same
  /// generator, so both phones walk the same attempts and land on the same lock.
  public static func make(seed: UInt64, level: KeysLevel) -> KeysLock {
    var random = SeededGenerator(seed: seed)
    let space = KeysSpace(level: level)
    while true {
      let code = (0..<level.dials).map { _ in random.below(level.symbols) }
      if let halves = split(code, space: space, random: &random) {
        return KeysLock(
          seed: seed, level: level, code: code, first: halves.first, second: halves.second)
      }
    }
  }

  /// Deals true clues in a shuffled order, each to the half with fewer, keeping a clue only when
  /// it narrows the two halves together and leaves its own half at least `fewestAlone` codes.
  private static func split(
    _ code: [Int], space: KeysSpace, random: inout SeededGenerator
  ) -> (first: [KeysClue], second: [KeysClue])? {
    let pool = random.shuffled(truths(about: code, level: space.level))
    var halves: [[KeysClue]] = [[], []]
    var alone = [space.all, space.all]
    var together = space.all
    for clue in pool {
      let side = halves[0].count <= halves[1].count ? 0 : 1
      guard halves[side].count < mostPerHalf else { continue }
      let allows = space.allowed(by: clue)
      let narrowed = together.intersection(allows)
      let ownHalf = alone[side].intersection(allows)
      guard narrowed.count < together.count, ownHalf.count >= fewestAlone else { continue }
      halves[side].append(clue)
      alone[side] = ownHalf
      together = narrowed
      if together.count == 1 { return (halves[0], halves[1]) }
    }
    return nil
  }

  /// Every clue of every kind that is true of `code`.
  static func truths(about code: [Int], level: KeysLevel) -> [KeysClue] {
    let dials = 0..<level.dials
    let symbols = 0..<level.symbols
    var clues: [KeysClue] = []
    for dial in dials {
      for symbol in symbols where symbol != code[dial] {
        clues.append(.isNot(dial: dial, symbol: symbol))
        clues.append(.isEither(dial: dial, a: min(symbol, code[dial]), b: max(symbol, code[dial])))
      }
    }
    for symbol in symbols {
      clues.append(.count(symbol: symbol, count: code.filter { $0 == symbol }.count))
    }
    for one in dials {
      for other in dials where other > one {
        clues.append(code[one] == code[other] ? .same(one, other) : .differ(one, other))
      }
    }
    return clues
  }
}

/// Every code a lock of one level could have, numbered, so a clue's codes are a set of numbers.
struct KeysSpace {
  let level: KeysLevel
  let codes: [[Int]]

  init(level: KeysLevel) {
    self.level = level
    var codes: [[Int]] = [[]]
    for _ in 0..<level.dials {
      codes = codes.flatMap { prefix in (0..<level.symbols).map { prefix + [$0] } }
    }
    self.codes = codes
  }

  var all: Set<Int> { Set(codes.indices) }

  func allowed(by clue: KeysClue) -> Set<Int> {
    Set(codes.indices.filter { clue.holds(codes[$0]) })
  }

  /// The codes every clue allows.
  func allowed(by clues: [KeysClue]) -> [[Int]] {
    codes.filter { code in clues.allSatisfy { $0.holds(code) } }
  }
}
