#if canImport(UIKit)
  import Design
  import QuizInterface
  import SwiftUI
  import Wire

  /// The couple quiz's card on the Us tab. Draws nothing until the server has answered with a pack,
  /// so a phone the quiz is closed to never sees it. The app sends `.appeared`: a card that draws
  /// nothing has no `.task` that would run.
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
      if let loaded = model.state.loaded {
        ModuleCard(
          QuizCopy.title,
          status: QuizCopy.cardLine(loaded.phase, pack: loaded.pack, partner: partner),
          step: QuizCopy.cardButton(loaded.phase), yourTurn: loaded.phase == .partnerDone,
          open: open
        ) {
          QuizCardArt()
        }
        .accessibilityIdentifier("quizCard")
      } else if case .failed = model.state {
        ModuleCard(QuizCopy.title, status: "Couldn't load the quiz.", step: "Try again") {
          model.send(.appeared)
        } art: {
          QuizCardArt()
        }
      }
    }
  }

  /// Two answers side by side: the quiz's mark.
  struct QuizCardArt: View {
    var body: some View {
      RowIcon(
        symbol: "bubble.left.and.bubble.right.fill", tint: .blushPink, size: Size.cardMark,
        style: .clay)
    }
  }
#endif
