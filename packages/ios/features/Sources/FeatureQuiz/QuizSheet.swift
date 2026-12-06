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
    @State private var choice: QuizAnswer?
    @Environment(\.dismiss) private var dismiss

    public init(model: QuizModel, partner: String?, plusSheet: @escaping () -> AnyView) {
      self.model = model
      self.partner = partner ?? QuizCopy.fallbackPartner
      self.plusSheet = plusSheet
    }

    public var body: some View {
      sheet
        .sheet(isPresented: $showsPlus, onDismiss: { model.send(.appeared) }, content: plusSheet)
    }

    private var isRefreshing: Bool {
      guard case .loading = model.state else { return false }
      return true
    }

    /// Each page with its actions pinned at the sheet's bottom edge: a question, the intro, the
    /// saved page (centred); anything else scrolls with its own buttons.
    @ViewBuilder private var sheet: some View {
      switch model.state {
      case .answering(let loaded, let draft):
        let quiz = loaded.pack.quiz
        let question =
          quiz.questions.indices.contains(draft.index) ? quiz.questions[draft.index] : nil
        BilletSheet(QuizCopy.title) {
          QuizQuestionPage(quiz: quiz, draft: draft, failure: loaded.failure, choice: $choice)
            .sheetBack(action: { model.send(draft.index > 0 ? .backTapped : .cancelTapped) })
        } primary: {
          let isLast = draft.index == quiz.questions.count - 1
          PrimaryButton(isLast ? "Send my answers" : "Continue") { model.send(.answered(choice)) }
            .disabled(!(question.map { QuizChoices.isComplete(choice, kind: $0.kind) } ?? false))
        } secondary: {
          SecondaryButton("Skip this one", style: .quiet) { model.send(.answered(nil)) }
        }
      case .idle, .loading, .restarting, .closed, .failed, .loaded, .saving:
        page(pinned)
      }
    }

    /// The loaded quiz a pinned page shows; a read again keeps the page it had (rule 20).
    private var pinned: QuizLoaded? {
      switch model.state {
      case .loaded(let loaded), .loading(let loaded?): loaded
      case .idle, .loading(nil), .restarting, .closed, .failed, .answering, .saving: nil
      }
    }

    @ViewBuilder private func page(_ pinned: QuizLoaded?) -> some View {
      if let pinned, pinned.phase == .notStarted || pinned.phase == .partnerDone {
        BilletSheet(QuizCopy.title) {
          intro
        } primary: {
          PrimaryButton("Start") { model.send(.startTapped) }
            .disabled(isRefreshing)
        } secondary: {
          SecondaryButton("Not now", style: .quiet) { dismiss() }
        }
      } else if let pinned, pinned.phase == .waiting {
        BilletSheet(QuizCopy.title, alignment: .center) {
          saved(pinned.pack)
        } primary: {
          PrimaryButton("Done") { dismiss() }
        } secondary: {
          SecondaryButton("Change my answers", style: .quiet) { model.send(.startTapped) }
            .disabled(isRefreshing)
        }
      } else {
        BilletSheet(QuizCopy.title) {
          VStack(alignment: .leading, spacing: Space.l) {
            content
            Text(QuizCopy.disclaimer)
              .font(.ourioCaption)
              .foregroundStyle(Ink.textTertiary)
          }
        }
      }
    }

    @ViewBuilder private var content: some View {
      switch model.state {
      case .idle, .loading(nil):
        LoadingState()
      case .loading(let loaded?), .restarting(let loaded):
        QuizResults(
          pack: loaded.pack, partner: partner, failure: loaded.failure,
          openPlus: { showsPlus = true }, answerAgain: {}, opened: model.opened)
      case .closed:
        EmptyState(symbol: "questionmark.bubble", title: "The quiz isn't here yet")
      case .failed:
        ErrorState { model.send(.appeared) }
      case .loaded(let loaded):
        QuizResults(
          pack: loaded.pack, partner: partner, failure: loaded.failure,
          openPlus: { showsPlus = true }, answerAgain: { model.send(.answerAgainTapped) },
          opened: model.opened)
      case .answering:
        EmptyView()
      case .saving:
        LoadingState("Saving your answers")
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
        Text(QuizCopy.disclaimer)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textTertiary)
      }
    }

    private func saved(_ pack: QuizPackResponse) -> some View {
      EmptyState(
        title: QuizCopy.savedTitle, text: QuizCopy.savedLine(paired: pack.paired, partner: partner)
      ) {
        QuizBothStates(partner: partner, paired: pack.paired)
      } actions: {
        EmptyView()
      }
    }
  }

  /// Where each of the two stands: my answers in, the partner's still to come.
  struct QuizBothStates: View {
    let partner: String
    let paired: Bool

    var body: some View {
      HStack(alignment: .top, spacing: Space.xl) {
        side(QuizCopy.youAnswered, symbol: "checkmark.bubble.fill", tint: .sage)
        if paired {
          side(QuizCopy.partnerNotYet(partner), symbol: "ellipsis.bubble.fill", tint: .blushPink)
        }
      }
      .accessibilityElement(children: .combine)
    }

    private func side(_ label: String, symbol: String, tint: Color) -> some View {
      VStack(spacing: Space.xs) {
        RowIcon(symbol: symbol, tint: tint, size: Size.cardMark, style: .clay)
        Text(label)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)
    }
  }

  /// One question at a time: its picture, the question, its options as rows or a scale. The
  /// sheet holds "Continue" and "Skip this one"; a skipped question isn't compared.
  struct QuizQuestionPage: View {
    let quiz: PairQuiz
    let draft: QuizDraft
    let failure: QuizFailure?
    @Binding var choice: QuizAnswer?

    private var question: QuizQuestion? {
      quiz.questions.indices.contains(draft.index) ? quiz.questions[draft.index] : nil
    }

    var body: some View {
      if let question {
        VStack(alignment: .leading, spacing: Space.m) {
          HStack(alignment: .top) {
            Text(QuizCopy.emoji(topic: question.topic))
              .font(.ourioLargeTitle)
              .accessibilityHidden(true)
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
        }
        // A new identity per question, so the choice starts from that question's kept answer.
        .id(draft.index)
        .onAppear { choice = draft.answers[question.id] }
      }
    }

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
