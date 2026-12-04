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
        ContentCard(
          QuizCopy.title,
          subtitle: QuizCopy.cardLine(loaded.phase, pack: loaded.pack, partner: partner)
        ) {
          PrimaryButton(QuizCopy.cardButton(loaded.phase), fullWidth: false, action: open)
        }
      } else if case .failed = model.state {
        ContentCard(QuizCopy.title, subtitle: "Couldn't load the quiz.") {
          RetryButton(compact: true) { model.send(.appeared) }
        }
      }
    }
  }
#endif
