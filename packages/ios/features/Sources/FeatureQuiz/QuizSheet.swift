#if canImport(UIKit)
  import Design
  import QuizInterface
  import SwiftUI
  import Wire

  /// The couple quiz: the intro, the questions, the saved page, and once both answered the answers
  /// side by side (free) with the reading (Plus) or the card that says what the reading holds.
  /// `plusSheet` is the app's Plus sheet, opened only by a tap on "See Ourio Plus".
  public struct QuizSheet: View {
    let model: QuizModel
    let partner: String
    let plusSheet: () -> AnyView
    @State private var showsPlus = false
    @Environment(\.dismiss) private var dismiss

    public init(model: QuizModel, partner: String?, plusSheet: @escaping () -> AnyView) {
      self.model = model
      self.partner = partner ?? QuizCopy.fallbackPartner
      self.plusSheet = plusSheet
    }

    public var body: some View {
      BilletSheet(QuizCopy.title) {
        VStack(alignment: .leading, spacing: Space.l) {
          content
          Text(QuizCopy.disclaimer)
            .font(.ourioCaption)
            .foregroundStyle(Ink.textTertiary)
        }
      }
      .sheet(isPresented: $showsPlus, onDismiss: { model.send(.appeared) }, content: plusSheet)
    }

    @ViewBuilder private var content: some View {
      switch model.state {
      case .idle, .loading, .restarting:
        LoadingState()
      case .closed:
        EmptyState(symbol: "questionmark.bubble", title: "The quiz isn't here yet")
      case .failed:
        ErrorState { model.send(.appeared) }
      case .loaded(let loaded):
        page(loaded)
      case .answering(let loaded, let draft):
        QuizQuestionPage(
          model: model, quiz: loaded.pack.quiz, draft: draft, failure: loaded.failure)
      case .saving:
        LoadingState("Saving your answers")
      }
    }

    @ViewBuilder private func page(_ loaded: QuizLoaded) -> some View {
      switch loaded.phase {
      case .notStarted, .partnerDone:
        intro
      case .waiting:
        saved(loaded.pack)
      case .compared:
        QuizResults(
          pack: loaded.pack, partner: partner, failure: loaded.failure,
          openPlus: { showsPlus = true }, answerAgain: { model.send(.answerAgainTapped) },
          opened: model.opened)
      }
    }

    private var intro: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        Text("How alike are your answers?")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text(
          "Ten questions for each of you, answered on your own. You'll see where your answers match. It doesn't measure your relationship and it isn't a test of anyone's personality."
        )
        .font(.ourioBody)
        .foregroundStyle(Ink.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        PrimaryButton("Start") { model.send(.startTapped) }
        SecondaryButton("Not now") { dismiss() }
      }
    }

    private func saved(_ pack: QuizPackResponse) -> some View {
      VStack(alignment: .leading, spacing: Space.m) {
        Text("Your answers are saved")
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text(
          pack.paired
            ? "When \(partner) answers, you'll both see them side by side."
            : "Invite your partner to compare. Once they answer, you'll both see your answers side by side."
        )
        .font(.ourioBody)
        .foregroundStyle(Ink.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        PrimaryButton("Done") { dismiss() }
        SecondaryButton("Change my answers") { model.send(.startTapped) }
      }
    }
  }

  /// One question at a time: its options as rows, "Continue" once something is chosen, and
  /// "Skip this one". A skipped question isn't compared.
  struct QuizQuestionPage: View {
    let model: QuizModel
    let quiz: PairQuiz
    let draft: QuizDraft
    let failure: QuizFailure?
    @State private var choice: QuizAnswer?

    private var question: QuizQuestion? {
      quiz.questions.indices.contains(draft.index) ? quiz.questions[draft.index] : nil
    }

    var body: some View {
      if let question {
        VStack(alignment: .leading, spacing: Space.m) {
          HStack {
            PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
            Spacer()
            Text(QuizCopy.progress(draft.index, of: quiz.questions.count))
              .font(.ourioCaption)
              .monospacedDigit()
              .foregroundStyle(Ink.textSecondary)
          }
          Text(question.question)
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
          if case .multi(_, _, let max) = question.kind {
            Text(max == 1 ? "Pick one." : "Pick up to \(max).")
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
          }
          if case .scale(let low, let high, let points) = question.kind {
            ScalePicker(
              question.question, points: points, low: low, high: high, value: scaleValue
            ) { point in
              choice = .scale(value: point)
            }
          } else {
            choiceRows(question)
          }
          if failure == .unavailable {
            ErrorLine("Couldn't send your answers. Try again.")
          }
          PrimaryButton(isLast ? "Send my answers" : "Continue") { model.send(.answered(choice)) }
            .disabled(!QuizChoices.isComplete(choice, kind: question.kind))
          SecondaryButton("Skip this one") { model.send(.answered(nil)) }
        }
        // A new identity per question, so the choice starts from that question's kept answer.
        .id(draft.index)
        .onAppear { choice = draft.answers[question.id] }
      }
    }

    private var isLast: Bool { draft.index == quiz.questions.count - 1 }

    private var scaleValue: Int? {
      if case .scale(let value) = choice { return value }
      return nil
    }

    private func choiceRows(_ question: QuizQuestion) -> some View {
      GroupedSection {
        ForEach(QuizChoices.rows(question), id: \.id) { row in
          Button {
            choice = QuizChoices.toggled(choice, row: row, kind: question.kind)
          } label: {
            Row(row.label) {
              if QuizChoices.isChosen(row, in: choice) {
                Image(systemName: "checkmark")
                  .foregroundStyle(Ink.accentText)
                  .accessibilityLabel("Chosen")
              }
            }
          }
          .buttonStyle(RowButtonStyle())
        }
      }
    }
  }
#endif
