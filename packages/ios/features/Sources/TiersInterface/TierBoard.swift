import Foundation

/// One partner's list while it is being ranked: which row each card is in, and the card picked
/// by a tap, waiting for a tap on a row (docs/tier-lists.md#rank). Dragging, tapping and the
/// VoiceOver actions all end in `place`. `order` is where the cards sit within their rows; the
/// server keeps rows only, so a list read again shows each row in the theme's order.
public struct TierBoard: Equatable, Sendable {
  public let cards: [TierCard]
  public private(set) var rows: Ranking
  public private(set) var picked: String?
  private var order: [String]

  public init(cards: [TierCard], rows: Ranking = [:]) {
    self.cards = cards
    let known = Set(cards.map(\.id))
    self.rows = rows.filter { known.contains($0.key) }
    picked = nil
    order = cards.map(\.id)
  }

  /// Puts a card in a row, or back among the cards still to place with nil. With `index`, the
  /// card goes before the card at that place in the row (the cards already there, itself left
  /// out), or last past the end; without, it takes its place in the theme's order.
  public mutating func place(_ card: String, in row: TierRow?, at index: Int? = nil) {
    guard cards.contains(where: { $0.id == card }) else { return }
    rows[card] = row
    if picked == card { picked = nil }
    order.removeAll { $0 == card }
    let neighbours = order.filter { rows[$0] == row }
    let position = index ?? themePosition(of: card, among: neighbours)
    if neighbours.indices.contains(position),
      let before = order.firstIndex(of: neighbours[position])
    {
      order.insert(card, at: before)
    } else if let last = neighbours.last, let after = order.firstIndex(of: last) {
      order.insert(card, at: after + 1)
    } else {
      order.append(card)
    }
  }

  /// How many of `neighbours` come before `card` in the theme.
  private func themePosition(of card: String, among neighbours: [String]) -> Int {
    let theme = cards.map(\.id)
    guard let own = theme.firstIndex(of: card) else { return neighbours.count }
    return neighbours.filter { (theme.firstIndex(of: $0) ?? 0) < own }.count
  }

  /// A tap on a card picks it, or puts it down when it is already picked.
  public mutating func pick(_ card: String) {
    guard cards.contains(where: { $0.id == card }) else { return }
    picked = picked == card ? nil : card
  }

  /// A tap on a row places the picked card there; nothing happens with none picked.
  public mutating func tapRow(_ row: TierRow) {
    guard let picked else { return }
    place(picked, in: row)
  }

  /// A tap on "Still to place" puts the picked card back there.
  public mutating func tapUnplaced() {
    guard let picked else { return }
    place(picked, in: nil)
  }

  public func cards(in row: TierRow) -> [TierCard] {
    ordered.filter { rows[$0.id] == row }
  }

  public var unplaced: [TierCard] {
    ordered.filter { rows[$0.id] == nil }
  }

  private var ordered: [TierCard] {
    let byId = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
    return order.compactMap { byId[$0] }
  }

  public var placedCount: Int { cards.count - unplaced.count }

  public var isComplete: Bool { unplaced.isEmpty && !cards.isEmpty }

  public func row(of card: String) -> TierRow? { rows[card] }
}
