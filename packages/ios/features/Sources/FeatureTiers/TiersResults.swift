#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Before the lists open: where the partner put three cards, the same three for both. Optional.
  struct TiersGuessPage: View {
    let model: TiersModel
    let game: TierGame
    let guesses: Ranking
    let partner: String
    let sending: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(TiersCopy.guessTitle(partner: partner))
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
        Text(TiersCopy.guessLine(partner: partner))
          .font(.ourioBody)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        ForEach(game.guessCards, id: \.self) { id in
          if let card = game.card(id) {
            guess(card)
          }
        }
      }
    }

    private func guess(_ card: TierCard) -> some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(card.emoji.map { "\($0) \(card.word)" } ?? card.word)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        // Five chips sharing the row: a segmented control's minimum widths would push the
        // page past its margins on a narrow phone.
        HStack(spacing: Space.xs) {
          ForEach(TierRow.allCases, id: \.self) { row in
            FilterChip(row.letter, isSelected: guesses[card.id] == row, fullWidth: true) {
              model.send(.guessed(card: card.id, row: row))
            }
            .accessibilityLabel(TiersCopy.moveTo(row))
            .accessibilityIdentifier("tiersGuess-\(card.id)-\(row.letter)")
          }
        }
        .haptic(.selection, trigger: guesses[card.id])
      }
    }
  }

  /// Both lists, row by row, the cards in the same row, the ones furthest apart, and the guesses.
  struct TiersSideBySide: View {
    let model: TiersModel
    let game: TierGame
    let home: TiersHome
    let partner: String
    let openPlus: () -> Void

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
        if let result = game.result, let mine = game.mine {
          header(result)
          columns(mine.ranking, result)
          summary(mine.ranking, result)
          together
        }
      }
      .onAppear { model.sideBySideOpened() }
    }

    /// "Make one together", or the list already made; without Plus it opens the Plus sheet.
    @ViewBuilder private var together: some View {
      switch home.plus {
      case .active:
        SecondaryButton(game.together == nil ? TiersCopy.makeTogether : TiersCopy.openTogether) {
          model.send(.togetherTapped)
        }
        .accessibilityIdentifier("tiersTogether")
      case .offered:
        Text(TiersCopy.togetherPlusLine)
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        SecondaryButton(TiersCopy.makeTogether, action: openPlus)
      case .closed:
        EmptyView()
      }
    }

    private func header(_ result: TierResult) -> some View {
      VStack(alignment: .leading, spacing: Space.xs) {
        Text("\(game.theme.emoji) \(game.theme.title)")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text(TiersCopy.sameRowHeader(result.sameRow.count, of: game.theme.cards.count))
          .font(.ourioCallout)
          .monospacedDigit()
          .foregroundStyle(Ink.textSecondary)
      }
    }

    private func columns(_ mine: Ranking, _ result: TierResult) -> some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Card {
          VStack(alignment: .leading, spacing: Space.m) {
            names
            rows(mine, result)
          }
        }
        legend
      }
    }

    /// "You" and the partner over their columns, the row letters' width left free.
    private var names: some View {
      HStack(alignment: .firstTextBaseline, spacing: Space.m) {
        Text(TierRow.s.letter)
          .font(.ourioHeadline)
          .hidden()
        name(TiersCopy.you)
        name(TiersCopy.sentenceName(partner))
      }
      .accessibilityHidden(true)
    }

    private func name(_ text: String) -> some View {
      Text(text)
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the honey chips mean.
    private var legend: some View {
      HStack(spacing: Space.xs) {
        Chip(TiersCopy.sameRowTitle, style: .honey)
        Text(TiersCopy.sameRowLegend)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
    }

    private func rows(_ mine: Ranking, _ result: TierResult) -> some View {
      ForEach(TierRow.allCases, id: \.self) { row in
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
          Text(row.letter)
            .font(.ourioHeadline)
            .foregroundStyle(Ink.text)
          side(TiersCopy.you, row: row, ranking: mine, same: result.sameRow)
          side(partner, row: row, ranking: result.partner, same: result.sameRow)
        }
      }
    }

    private func side(_ who: String, row: TierRow, ranking: Ranking, same: [String]) -> some View {
      let cards = game.theme.cards.filter { ranking[$0.id] == row }
      return FlowRow(spacing: Space.xs) {
        ForEach(cards) { card in
          Chip(
            card.emoji ?? card.word,
            style: same.contains(card.id) ? .honey : .tinted(TierTint.color(row)))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(who), \(TiersCopy.rowLabel(row, cards: cards))")
    }

    private func summary(_ mine: Ranking, _ result: TierResult) -> some View {
      GroupedSection {
        Row(TiersCopy.sameRowTitle, detail: words(result.sameRow)) { EmptyView() }
        Row(TiersCopy.furthestTitle, detail: furthest(mine, result)) { EmptyView() }
        GuessRow(
          title: result.myGuesses.isEmpty
            ? TiersCopy.noGuesses : TiersCopy.myGuesses(result.myGuesses),
          lines: result.myGuesses.map { line in
            TiersCopy.myGuess(line, word: word(line.card), partner: partner)
          })
        GuessRow(
          title: result.partnerGuesses.isEmpty
            ? TiersCopy.noGuesses
            : TiersCopy.partnerGuesses(result.partnerGuesses, partner: partner),
          lines: result.partnerGuesses.map { line in
            TiersCopy.partnerGuess(line, word: word(line.card), partner: partner)
          })
      }
    }

    private func word(_ id: String) -> String {
      game.card(id)?.word ?? id
    }

    private func words(_ ids: [String]) -> String {
      ids.isEmpty ? "None" : ids.map(word).joined(separator: ", ")
    }

    private func furthest(_ mine: Ranking, _ result: TierResult) -> String {
      guard !result.furthest.isEmpty else { return TiersCopy.nothingFar }
      return result.furthest.compactMap { id in
        guard let mineRow = mine[id], let theirs = result.partner[id] else { return nil }
        return "\(word(id)) \(TiersCopy.apart(mineRow, theirs))"
      }.joined(separator: ", ")
    }
  }

  /// "Your guesses: 2 of 3 right"; a tap shows the three.
  struct GuessRow: View {
    let title: String
    let lines: [String]
    @State private var open = false

    var body: some View {
      Button {
        open.toggle()
      } label: {
        Row(title, detail: open ? lines.joined(separator: "\n") : nil) {
          if !lines.isEmpty { RowChevron() }
        }
      }
      .buttonStyle(RowButtonStyle())
      .disabled(lines.isEmpty)
    }
  }
#endif
