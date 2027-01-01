#if canImport(UIKit)
  import BilletKit
  import Design
  import RecapInterface
  import SwiftUI

  /// The weekly recap's card on the Us tab. Before the server answers it draws what it showed last
  /// launch; a phone that has never had a week, or has none to show now, draws nothing. The app
  /// sends `.appeared`: a card that draws nothing has no `.task` that would run.
  public struct RecapCard: View {
    let model: RecapModel
    let cat: String
    let open: () -> Void

    public init(model: RecapModel, cat: String, open: @escaping () -> Void) {
      self.model = model
      self.cat = cat
      self.open = open
    }

    public var body: some View {
      let face = model.face(live: liveWords)
      card(face)
        .onChange(of: face, initial: true) { _, face in model.remember(face) }
    }

    private var liveWords: CardWords? {
      guard case .loaded(let week) = model.state else { return nil }
      return CardWords(status: RecapCopy.cardLine(week.counts, cat: cat), step: RecapCopy.open)
    }

    @ViewBuilder private func card(_ face: CardFace) -> some View {
      switch face {
      case .live(let words), .remembered(let words):
        ModuleCard(RecapCopy.title, status: words.status, step: words.step, open: open) {
          RecapCardArt()
        }
        .accessibilityIdentifier("recapCard")
      case .placeholder:
        // A phone that has never had a week draws no placeholder: the recap is closed or quiet for
        // most phones, and a placeholder that then went away would move every card under it.
        EmptyView()
      case .failed:
        ModuleCard(RecapCopy.title, status: RecapCopy.failed, step: "Try again") {
          model.send(.appeared)
        } art: {
          RecapCardArt()
        }
        .accessibilityIdentifier("recapCard")
      case .hidden:
        EmptyView()
      }
    }
  }

  /// A week on a calendar page: the recap's mark.
  struct RecapCardArt: View {
    var body: some View {
      RowIcon(symbol: "calendar", tint: .sage, size: ModuleCardMetrics.art, style: .clay)
    }
  }
#endif
