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
    @Environment(\.haptics) private var haptics

    public init(model: QuizModel, partner: String?, plusSheet: @escaping () -> AnyView) {
      self.model = model
      self.partner = partner ?? QuizCopy.fallbackPartner
      self.plusSheet = plusSheet
    }

    public var body: some View {
      sheet
        .haptic(trigger: model.state, QuizSheetHaptics.pick)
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
        BilletSheet(
          QuizCopy.title, subtitle: QuizCopy.progress(draft.index, of: quiz.questions.count)
        ) {
          QuizQuestionPage(quiz: quiz, draft: draft, failure: loaded.failure, choice: $choice)
            .sheetBack(action: { model.send(draft.index > 0 ? .backTapped : .cancelTapped) })
        } primary: {
          let isLast = draft.index == quiz.questions.count - 1
          PrimaryButton(isLast ? "Send my answers" : "Continue") { model.send(.answered(choice)) }
            .disabled(!(question.map { QuizChoices.isComplete(choice, kind: $0.kind) } ?? false))
        } secondary: {
          SecondaryButton("Skip this one", style: .quiet) {
            haptics.play(.selection)
            model.send(.answered(nil))
          }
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
        // The bar's close is the one way out; Play is the one thing to do. Every page of the quiz is
        // as tall as its questions, so the sheet never changes height between them.
        BilletSheet(QuizCopy.title) {
          intro
        } primary: {
          PrimaryButton("Play", symbol: "play.fill") { model.send(.startTapped) }
            .disabled(isRefreshing)
        }
      } else if let pinned, pinned.phase == .waiting {
        // Nothing to do but wait: the bar's close is the way out, and changing the answers is the
        // one quieter step left.
        BilletSheet(QuizCopy.title) {
          saved(pinned.pack)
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
      GameIntro(QuizCopy.introLine) {
        QuizIntroArt(partner: partner)
          .gameArtCard()
      } detail: {
        Text(QuizCopy.disclaimer)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textTertiary)
      }
    }

    private func saved(_ pack: QuizPackResponse) -> some View {
      EmptyState(
        title: QuizCopy.savedTitle, text: QuizCopy.savedLine(paired: pack.paired, partner: partner)
      ) {
        QuizIntroArt(partner: partner)
          .gameArtCard()
      } actions: {
        QuizBothStates(partner: partner, paired: pack.paired)
          .padding(.top, Space.s)
        SecondaryButton("Change my answers", style: .quiet) { model.send(.startTapped) }
          .disabled(isRefreshing)
      }
    }
  }

  /// The quiz's haptics, read from its state: answers sent is a success, a failed send a miss.
  enum QuizSheetHaptics {
    static func pick(_ old: QuizMachine.State, _ new: QuizMachine.State) -> Haptic? {
      guard case .saving = old else { return nil }
      switch new {
      case .loaded(let loaded) where loaded.phase == .waiting || loaded.phase == .compared:
        return .success
      case .answering(let loaded, _) where loaded.failure != nil:
        return .wrong
      case .idle, .loading, .restarting, .closed, .failed, .loaded, .answering, .saving:
        return nil
      }
    }
  }

  /// Two answer slips side by side, the same topics in the same order and two of them alike:
  /// what the quiz shows at the end, as its picture.
  struct QuizIntroArt: View {
    let partner: String

    private struct Answer {
      let symbol: String
      let tint: Color
    }

    private static let home = Answer(symbol: "house.fill", tint: .sage)
    private static let trip = Answer(symbol: "suitcase.fill", tint: .honey)
    private static let mine = [home, Answer(symbol: "moon.fill", tint: .blushPink), trip]
    private static let theirs = [home, Answer(symbol: "sun.max.fill", tint: .honeyBright), trip]

    var body: some View {
      HStack(alignment: .top, spacing: Space.l) {
        slip(QuizCopy.you, Self.mine)
        slip(QuizCopy.pictureCaption(partner), Self.theirs)
      }
      .accessibilityHidden(true)
    }

    private func slip(_ name: String, _ answers: [Answer]) -> some View {
      VStack(spacing: Space.s) {
        ForEach(answers.indices, id: \.self) { index in
          RowIcon(
            symbol: answers[index].symbol, tint: answers[index].tint, size: Size.cardMark,
            style: .clay)
        }
        Text(name)
          .font(.ourioMicro)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity)
    }
  }

  /// Where each of the two stands, one short line each: my answers in, the partner's to come.
  struct QuizBothStates: View {
    let partner: String
    let paired: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        line(QuizCopy.youAnswered, symbol: "checkmark.circle.fill", tint: .sage)
        if paired {
          line(QuizCopy.partnerNotYet(partner), symbol: "ellipsis.circle.fill", tint: .blushPink)
        }
      }
      .accessibilityElement(children: .combine)
    }

    private func line(_ label: String, symbol: String, tint: Color) -> some View {
      Label {
        Text(label)
          .font(.ourioCallout)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: symbol)
          .foregroundStyle(tint)
      }
    }
  }

  /// One question at a time: its picture, the question, its options as rows or a scale. The
  /// sheet holds "Continue" and "Skip this one"; a skipped question isn't compared.
  struct QuizQuestionPage: View {
    let quiz: PairQuiz
    let draft: QuizDraft
    let failure: QuizFailure?
    @Binding var choice: QuizAnswer?
    @Environment(\.haptics) private var haptics

    private var question: QuizQuestion? {
      quiz.questions.indices.contains(draft.index) ? quiz.questions[draft.index] : nil
    }

    var body: some View {
      if let question {
        VStack(alignment: .leading, spacing: Space.m) {
          Text(question.question)
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
          if case .multi(_, _, let max) = question.kind,
            let hint = QuizCopy.pickHint(question: question.question, max: max)
          {
            Text(hint)
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
          }
          if case .scale(let low, let high, let points) = question.kind {
            ScalePicker(
              question.question, points: points, low: low, high: high, value: scaleValue
            ) { point in
              choice = .scale(value: point)
              haptics.play(.selection)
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
            haptics.play(.selection)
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
