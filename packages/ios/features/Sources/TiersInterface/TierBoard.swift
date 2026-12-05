import Foundation

/// One partner's list while it is being ranked: which row each card is in, and the card picked
/// by a tap, waiting for a tap on a row (docs/tier-lists.md#rank). Dragging, tapping and the
/// VoiceOver actions all end in `place`.
public struct TierBoard: Equatable, Sendable {
  public let cards: [TierCard]
  public private(set) var rows: Ranking
  public private(set) var picked: String?

  public init(cards: [TierCard], rows: Ranking = [:]) {
    self.cards = cards
    let known = Set(cards.map(\.id))
    self.rows = rows.filter { known.contains($0.key) }
    picked = nil
  }

  /// Puts a card in a row, or back among the cards still to place with nil.
  public mutating func place(_ card: String, in row: TierRow?) {
    guard cards.contains(where: { $0.id == card }) else { return }
    rows[card] = row
    if picked == card { picked = nil }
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
    cards.filter { rows[$0.id] == row }
  }

  public var unplaced: [TierCard] {
    cards.filter { rows[$0.id] == nil }
  }

  public var placedCount: Int { cards.count - unplaced.count }

  public var isComplete: Bool { unplaced.isEmpty && !cards.isEmpty }

  public func row(of card: String) -> TierRow? { rows[card] }
}
