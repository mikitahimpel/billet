#if canImport(UIKit)
  import BilletKit
  import Design
  import QuizInterface
  import SwiftUI
  import Wire

  /// The couple quiz's card on the Us tab. Before the server answers it draws what it showed last
  /// launch, or its placeholder on a phone that has never asked, at its full height; a phone the
  /// quiz is closed to draws nothing. The app sends `.appeared`: a card that draws nothing has no
  /// `.task` that would run.
  public struct QuizCard: View {
    let model: QuizModel
    let partner: String
    let open: () -> Void

    public init(model: QuizModel, partner: String?, open: @escaping () -> Void) {
      self.model = model
      self.partner = partner ?? QuizCopy.fallbackPartner
      self.open = open
    }

    public var body: some View {
      let face = model.face(live: liveWords)
      card(face)
        .onChange(of: face, initial: true) { _, face in model.remember(face) }
    }

    private var liveWords: CardWords? {
      guard let loaded = model.state.loaded else { return nil }
      return CardWords(
        status: QuizCopy.cardLine(loaded.phase, pack: loaded.pack, partner: partner),
        step: QuizCopy.cardButton(loaded.phase), yourTurn: loaded.phase == .partnerDone)
    }

    @ViewBuilder private func card(_ face: CardFace) -> some View {
      switch face {
      case .live(let words), .remembered(let words):
        ModuleCard(
          QuizCopy.title, status: words.status, step: words.step, yourTurn: words.yourTurn,
          open: open
        ) {
          QuizCardArt()
        }
        .accessibilityIdentifier("quizCard")
      case .placeholder:
        ModuleCard.placeholder(QuizCopy.title) { QuizCardArt() }
          .accessibilityIdentifier("quizCard")
      case .failed:
        ModuleCard(QuizCopy.title, status: "Couldn't load the quiz.", step: "Try again") {
          model.send(.appeared)
        } art: {
          QuizCardArt()
        }
        .accessibilityIdentifier("quizCard")
      case .hidden:
        EmptyView()
      }
    }
  }

  /// Two answers side by side: the quiz's mark.
  struct QuizCardArt: View {
    var body: some View {
      RowIcon(
        symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink, size: ModuleCardMetrics.art,
        style: .clay)
    }
  }
#endif
