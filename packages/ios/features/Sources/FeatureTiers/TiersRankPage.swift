#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Ranking: the five rows, the cards still to place, and "Done" once every card has a row
  /// (docs/tier-lists.md#rank). A card moves by dragging it onto a row, by a tap on it and a tap
  /// on a row, or by its VoiceOver actions; all three end in the same board move.
  struct TiersRankPage: View {
    let model: TiersModel
    let game: TierGame
    let board: TierBoard
    let droppable: Bool
    let sending: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        HStack {
          PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
          Spacer()
          Text(TiersCopy.placed(board.placedCount, of: board.cards.count))
            .font(.ourioCaption)
            .monospacedDigit()
            .foregroundStyle(Ink.textSecondary)
        }
        Text("\(game.theme.emoji) \(game.theme.title)")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
        ForEach(TierRow.allCases, id: \.self) { row in
          TierLane(model: model, row: row, board: board)
        }
        UnplacedLane(model: model, board: board)
        PrimaryButton(sending ? "Saving your list" : "Done") { model.send(.rankingDone) }
          .disabled(!board.isComplete || sending)
          .accessibilityIdentifier("tiersRankDone")
        if !board.isComplete {
          Text(TiersCopy.placeEvery)
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
        }
        if droppable {
          SecondaryButton(TiersCopy.dropGame) { model.send(.dropTapped) }
        }
      }
    }
  }

  /// The row tints, top first: the design package's own colours in a fixed order.
  enum TierTint {
    static func color(_ row: TierRow) -> Color {
      switch row {
      case .s: .honey
      case .a: .honeyBright
      case .b: .sage
      case .c: .lilac
      case .d: .blushPink
      }
    }
  }

  /// One row: its letter and its cards. A card dropped on it, or a tap while a card is picked,
  /// places the card here.
  struct TierLane: View {
    let model: TiersModel
    let row: TierRow
    let board: TierBoard
    @State private var targeted = false

    private var cards: [TierCard] { board.cards(in: row) }
    private var waiting: Bool { targeted || board.picked != nil }

    var body: some View {
      HStack(alignment: .firstTextBaseline, spacing: Space.m) {
        Text(row.letter)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .accessibilityHidden(true)
        FlowRow {
          ForEach(cards) { card in
            TierCardChip(model: model, card: card, row: row, picked: board.picked == card.id)
          }
          if waiting {
            Text(TiersCopy.putHere)
              .font(.ourioCaption)
              .foregroundStyle(Ink.textTertiary)
              .accessibilityHidden(true)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(Space.m)
      .wellSurface()
      .contentShape(Rectangle())
      .onTapGesture { model.send(.board(.tapRow(row))) }
      .dropDestination(for: String.self) { ids, _ in
        guard let id = ids.first else { return false }
        model.send(.board(.place(id, row)))
        return true
      } isTargeted: {
        targeted = $0
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(TiersCopy.rowLabel(row, cards: cards))
    }
  }

  /// "Still to place": the cards without a row. A card dropped here, or a tap while one is picked,
  /// takes it out of its row.
  struct UnplacedLane: View {
    let model: TiersModel
    let board: TierBoard

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(TiersCopy.stillToPlace)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        FlowRow {
          ForEach(board.unplaced) { card in
            TierCardChip(model: model, card: card, row: nil, picked: board.picked == card.id)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
      .onTapGesture { model.send(.board(.tapUnplaced)) }
      .dropDestination(for: String.self) { ids, _ in
        guard let id = ids.first else { return false }
        model.send(.board(.place(id, nil)))
        return true
      }
    }
  }

  /// One card: its emoji and word. A tap picks it; a long press drags it; VoiceOver moves it with
  /// one action per row.
  struct TierCardChip: View {
    let model: TiersModel
    let card: TierCard
    let row: TierRow?
    let picked: Bool

    private var title: String {
      card.emoji.map { "\($0) \(card.word)" } ?? card.word
    }

    private var style: Chip.Style {
      if picked { return .honey }
      return row.map { .tinted(TierTint.color($0)) } ?? .quiet
    }

    var body: some View {
      Button {
        model.send(.board(.pick(card.id)))
      } label: {
        HStack(spacing: Space.xs) {
          if card.picture?.photoKey != nil {
            CardPictureMark(model: model, card: card)
          }
          Chip(card.picture?.photoKey == nil ? title : card.word, style: style)
        }
      }
      .buttonStyle(PressScaleStyle())
      .draggable(card.id)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(TiersCopy.cardLabel(card, row: row))
      .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
      .accessibilityActions {
        ForEach(TierRow.allCases, id: \.self) { target in
          Button(TiersCopy.moveTo(target)) { model.send(.board(.place(card.id, target))) }
        }
        Button(TiersCopy.notPlaced) { model.send(.board(.place(card.id, nil))) }
      }
      .accessibilityIdentifier("tiersCard-\(card.id)")
    }
  }
#endif
