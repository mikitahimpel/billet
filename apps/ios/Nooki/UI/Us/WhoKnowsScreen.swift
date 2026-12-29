import FeatureUs
import MomentsInterface
import WidgetInterface
import WidgetUI
import SwiftUI
import Design
import UsInterface
import Wire
import ProfileInterface

struct WhoKnowsScreen: View {
    let state: HomeState
    let model: WhoKnowsModel

    @Environment(ServerSession.self) private var session: ServerSession?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The round whose intro this phone has shown, so the host greets once a day.
    @AppStorage("whoKnows.introRound") private var introRound = ""
    @State private var tapped = 0

    private var partner: PartnerWords { state.partnerWords }
    private var subject: String { model.isSubject ? state.viewer : state.otherPartner }

    var body: some View {
        sheet
            .haptic(.confirm, trigger: tapped)
            .task { await refresh() }
    }

    /// One sheet shape per page: a state alone in the sheet is centred, the intro is the game template with Play at
    /// the bottom, a question scrolls on its own.
    @ViewBuilder private var sheet: some View {
        if let round = introducing {
            BilletSheet(Self.title, subtitle: subtitle) {
                intro(round)
            } primary: {
                PrimaryButton("Play", symbol: "play.fill") {
                    withAnimation(reduceMotion ? Motion.fade() : Motion.spring(0.3)) { introRound = round.id }
                }
            }
        } else if let question = asking {
            BilletSheet(Self.title, subtitle: subtitle, scrolls: false) {
                ask(question)
            }
        } else if model.phase == .revealed {
            BilletSheet(Self.title, subtitle: subtitle, scrolls: false) {
                revealed
            }
        } else {
            BilletSheet(Self.title, subtitle: subtitle) {
                lone
            }
        }
    }

    private static let title = "Who knows who"

    private func refresh() async {
        await model.load()
        if model.lacksQuestions { await session?.refreshGuessCatalog() }
    }

    /// Today's round, while its intro hasn't been shown on this phone.
    private var introducing: GuessRound? {
        guard model.phase == .answerAboutYou || model.phase == .guessAboutPartner else { return nil }
        guard let round = model.response?.round, model.answers.isEmpty, introRound != round.id else { return nil }
        return round
    }

    private var asking: GuessQuestion? {
        guard model.phase == .answerAboutYou || model.phase == .guessAboutPartner else { return nil }
        return model.current
    }

    /// The partner's progress while the round is still hidden. Waiting shows it under its own bar instead.
    private var subtitle: String? {
        switch model.phase {
        case .answerAboutYou, .guessAboutPartner:
            "\(partner.sentenceStart) answered \(model.partnerAnswered) of \(model.total)"
        case .revealed: "Today's results"
        case .offline: "Offline"
        case .loading, .unpaired, .waitingForPartner: nil
        }
    }

    /// Everything that is one state alone in the sheet, which centres it.
    @ViewBuilder private var lone: some View {
        switch model.phase {
        case .loading:
            LoadingState("Opening today's round")
        case .unpaired:
            EmptyState(title: "Pair up to play", text: "It's a game for two phones.") {
                GameIntroPoster(state: state, game: .whoKnows)
            } actions: {
                PairToPlayButton()
            }
        case .offline:
            EmptyState(icon: UsGlyph(symbol: "wifi.slash", tint: .sky), title: "Can't reach today's round",
                       text: "The answers wait in your room on the server.") {
                RetryButton { Task { await model.load() } }
            }
        case .answerAboutYou, .guessAboutPartner:
            if model.lacksQuestions {
                // The catalog refresh failed or came back without today's questions.
                EmptyState(icon: UsGlyph(symbol: "questionmark.bubble.fill", tint: .honey),
                           title: "Can't load today's questions", text: "Check your connection and try again.") {
                    RetryButton { Task { await refresh() } }
                }
            } else {
                LoadingState("Opening today's round")
            }
        case .waitingForPartner:
            waiting
        case .revealed:
            EmptyView()
        }
    }

    private var revealed: some View {
        VStack(spacing: Space.m) {
            if model.lacksQuestions {
                VStack(spacing: Space.s) {
                    ErrorLine("Some questions didn't load.")
                    RetryButton(compact: true) { Task { await refresh() } }
                }
                .padding(.top, Space.s)
            }
            WhoKnowsReveal(state: state, model: model, openDates: openDates)
        }
    }

    // MARK: Intro

    private func intro(_ round: GuessRound) -> some View {
        GameIntro(model.isSubject
                  ? "Today's round is about you: answer \(model.total) questions, \(partner.subject) guesses."
                  : "Today's round is about \(partner.subject): guess how they answer \(model.total) questions.") {
            WhoKnowsArt(name: "WhoKnows-host", size: GameIntroMetrics.art)
        } detail: {
            Text("Nobody sees a thing until you're both done.")
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Question

    private func ask(_ question: GuessQuestion) -> some View {
        let number = model.answers.count + 1
        return ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                WhoKnowsProgress(done: model.answers.count, total: model.total)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Question \(number) of \(model.total)")
                HStack(spacing: Space.s) {
                    Monogram(partner: subject, profile: state.profile, size: 28)
                        .accessibilityHidden(true)
                    Text(model.isSubject ? "About you" : "About \(partner.subject)")
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.textSecondary)
                }
                Text(WhoKnowsModel.text(question, isSubject: model.isSubject, subject: partner))
                    .font(.ourioTitle)
                    .foregroundStyle(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: Space.m) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        Button { pick(index) } label: { WhoKnowsOption(letter: index, text: option) }
                            .buttonStyle(PressScaleStyle())
                            .accessibilityLabel(option)
                            .accessibilityHint(model.isSubject ? "Locks your answer" : "Locks your guess")
                    }
                }
                if model.unsent {
                    Text("That answer didn't send. Pick it again.")
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.accentText)
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.l)
            .id(question.id)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                               removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .ourioScrollEdges()
        .animation(reduceMotion ? Motion.fade() : Motion.spring(0.3), value: question.id)
    }

    private func pick(_ option: Int) {
        tapped += 1
        Task { await model.answer(option) }
    }

    // MARK: Waiting

    private var waiting: some View {
        EmptyState(title: "Waiting for \(partner.subject)",
                   text: "The answers open for you both once \(partner.subject) has answered all \(model.total).") {
            WhoKnowsArt(name: "WhoKnows-waiting", size: EmptyStateArt.size)
        } actions: {
            VStack(spacing: Space.s) {
                WhoKnowsProgress(done: model.partnerAnswered, total: model.total)
                    .accessibilityHidden(true)
                Text("\(partner.sentenceStart) answered \(model.partnerAnswered) of \(model.total)")
                    .font(.ourioCaption.monospacedDigit())
                    .foregroundStyle(Ink.textSecondary)
                    .contentTransition(.numericText())
                    .animation(Motion.spring(), value: model.partnerAnswered)
            }
        }
    }

    /// Date night, once this sheet has closed.
    private func openDates() {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { state.usRoute = .dates }
    }
}

// MARK: - Reveal

private struct WhoKnowsReveal: View {
    let state: HomeState
    let model: WhoKnowsModel
    var openDates: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0

    private var me: String { state.profile.name(of: state.viewer) }
    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        let reveal = model.reveal
        VStack(spacing: Space.l) {
            if step < reveal.count {
                ScrollView {
                    WhoKnowsRevealStep(state: state, model: model, item: reveal[step], index: step, total: reveal.count)
                        .id(step)
                        .transition(reduceMotion ? .opacity : .push(from: .trailing))
                }
                .ourioScrollEdges()
                PrimaryButton(step + 1 < reveal.count ? "Next" : "See the score") { advance() }
            } else {
                ScrollView { summary }.ourioScrollEdges()
                PrimaryButton("See them again") { withAnimation(animation) { step = 0 } }
            }
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.l)
        .padding(.bottom, Space.l)
    }

    private var animation: Animation { reduceMotion ? Motion.fade() : Motion.spring(0.3) }

    private func advance() {
        withAnimation(animation) { step += 1 }
    }

    private var summary: some View {
        VStack(spacing: Space.l) {
            Text(model.isSubject ? "\(partner.sentenceStart) got \(model.hits) of \(model.total) about you"
                                 : "You got \(model.hits) of \(model.total) about \(partner.subject)")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            if let week = model.score?.week {
                VStack(spacing: Space.s) {
                    Text("This week")
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.textSecondary)
                    // On the scores' baseline: centred, the dot would float by the trophy's empty band.
                    HStack(alignment: .firstTextBaseline, spacing: Space.l) {
                        tally(me, week.mine, leads: week.mine > week.partner)
                        Text("·").font(.ourioTitle).foregroundStyle(Ink.textTertiary)
                        tally(partner.sentenceStart, week.partner, leads: week.partner > week.mine)
                    }
                    Text(WhoKnowsModel.stake(week, partner: partner))
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Open Date night", action: openDates)
                        .buttonStyle(SecondaryButtonStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(CardMetrics.padding)
                .cardSurface(warm: true)
                .accessibilityElement(children: .contain)
            }

            HStack(spacing: Space.m) {
                Image(systemName: "sparkles")
                    .font(.ourioHeadline)
                    .foregroundStyle(Ink.accentText)
                VStack(alignment: .leading, spacing: 2) {
                    Text("+\(model.coinsEarned) coins")
                        .font(.ourioHeadline.monospacedDigit())
                        .foregroundStyle(Ink.text)
                    Text("\(WhoKnowsModel.roundCoins) for playing, \(WhoKnowsModel.hitCoins) for each right guess")
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(CardMetrics.padding)
            .cardSurface()
            .accessibilityElement(children: .combine)
        }
    }

    private func tally(_ name: String, _ points: Int, leads: Bool) -> some View {
        VStack(spacing: Space.xs) {
            ZStack {
                if leads { WhoKnowsArt(name: "WhoKnows-trophy", size: 56) }
            }
            .frame(height: 56)
            Text("\(points)")
                .font(.ourioLargeTitleDigits)
                .foregroundStyle(Ink.text)
            Text(name)
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
        }
        .frame(minWidth: 88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(points) \(points == 1 ? "point" : "points")\(leads ? ", leads the week" : "")")
    }
}

private struct WhoKnowsRevealStep: View {
    let state: HomeState
    let model: WhoKnowsModel
    let item: GuessReveal
    let index: Int
    let total: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var popped = false

    private var partner: PartnerWords { state.partnerWords }

    var body: some View {
        let question = model.question(item.question)
        let options = question?.options ?? []
        VStack(spacing: Space.l) {
            Text("Question \(index + 1) of \(total)")
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
            if let question {
                Text(WhoKnowsModel.text(question, isSubject: model.isSubject, subject: partner))
                    .font(.ourioTitle)
                    .foregroundStyle(Ink.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ZStack(alignment: .topTrailing) {
                WhoKnowsArt(name: item.hit ? "WhoKnows-hit" : "WhoKnows-miss", size: 160)
                if item.hit {
                    Chip("+\(WhoKnowsModel.hitCoins)", style: .honey)
                        .accessibilityHidden(true)
                }
            }
            .scaleEffect(popped || reduceMotion ? 1 : 0.6)
            .opacity(popped ? 1 : 0)
            Text(item.hit ? "Right!" : "Not quite")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
            VStack(spacing: Space.m) {
                if item.hit {
                    row(options, item.truth, label: "\(answerLabel) · \(guessLabel)", mark: .hit)
                } else {
                    row(options, item.guess, label: guessLabel, mark: .miss)
                    row(options, item.truth, label: answerLabel, mark: .truth)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear {
            withAnimation(reduceMotion ? Motion.fade() : Motion.spring(0.32)) {
                popped = true
            }
        }
        .haptic(item.hit ? .success : .wrong, trigger: popped)
    }

    private var answerLabel: String { model.isSubject ? "Your answer" : "\(partner.sentenceStartPossessive) answer" }
    private var guessLabel: String { model.isSubject ? "\(partner.sentenceStartPossessive) guess" : "Your guess" }

    private enum Mark { case hit, miss, truth }

    private func row(_ options: [String], _ option: Int, label: String, mark: Mark) -> some View {
        let text = options.indices.contains(option) ? options[option] : "Option \(option + 1)"
        let symbol = switch mark {
        case .hit: "checkmark.circle.fill"
        case .miss: "xmark.circle.fill"
        case .truth: "star.circle.fill"
        }
        let tint: Color = switch mark {
        case .hit, .truth: .honey
        case .miss: .blushPink
        }
        return HStack(spacing: Space.m) {
            Image(systemName: symbol)
                .font(.ourioTitle)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
                Text(text)
                    .font(.ourioHeadline)
                    .foregroundStyle(Ink.text)
                    .strikethrough(mark == .miss, color: .blushPink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: Radius.control, state: mark == .miss ? .rest : .selected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(text)\(mark == .miss ? ", wrong" : mark == .hit ? ", right" : "")")
    }
}

// MARK: - Pieces

private struct WhoKnowsProgress: View {
    let done: Int
    let total: Int

    var body: some View {
        ProgressBar(value: Double(done), total: Double(max(total, 1)))
            .animation(Motion.spring(0.25), value: done)
            .accessibilityLabel("Question \(min(done + 1, max(total, 1))) of \(max(total, 1))")
    }
}

private struct WhoKnowsOption: View {
    let letter: Int
    let text: String
    @ScaledMetric(relativeTo: .headline) private var disc: CGFloat = 32

    var body: some View {
        HStack(spacing: Space.m) {
            Text(String(UnicodeScalar(UInt8(65 + letter))))
                .font(.ourioHeadline)
                .foregroundStyle(Ink.accentText)
                .frame(width: disc, height: disc)
                .background(Circle().fill(Ink.well))
                .accessibilityHidden(true)
            Text(text)
                .font(.ourioHeadline)
                .foregroundStyle(Ink.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .cardSurface(radius: Radius.control)
        .contentShape(.rect(cornerRadius: Radius.control))
    }
}

struct WhoKnowsArt: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
