import Design
import FeatureSchool
import ProfileInterface
import SchoolInterface
import SwiftUI

/// The cat school, over the room so the cat is seen doing what is asked: the tricks and their stars, a lesson,
/// a routine being made, or the partner's routine playing. Nothing here runs out or is lost.
struct SchoolSheet: View {
    let store: SchoolStore
    let cat: String
    let partner: PartnerWords
    /// This phone's account, to say who taught a trick.
    let viewer: String?

    var body: some View {
        BilletSheet("Cat school", size: .fit) {
            if let desk = store.state.desk {
                VStack(alignment: .leading, spacing: Space.section) {
                    switch desk.screen {
                    case .closed, .list: list(desk)
                    case .lesson(let lesson): LessonView(lesson: lesson, cat: cat, saving: desk.saving, store: store)
                    case .routine(let routine): RoutineView(routine: routine, book: desk.book, cat: cat, partner: partner, store: store)
                    case .watching(let take): watching(take)
                    }
                }
                .sheetBack("the tricks", action: isInside(desk) ? { store.send(.back) } : nil)
                .haptic(trigger: desk.answer) { _, answer in answer.map { $0.did ? .success : .wrong } }
            }
        } primary: {
            if let desk = store.state.desk { primary(desk) }
        } secondary: {
            if let desk = store.state.desk { secondary(desk) }
        }
        .accessibilityIdentifier("schoolSheet")
    }

    private func isInside(_ desk: SchoolMachine.Desk) -> Bool {
        switch desk.screen {
        case .closed, .list: false
        case .lesson, .routine, .watching: true
        }
    }

    @ViewBuilder private func primary(_ desk: SchoolMachine.Desk) -> some View {
        switch desk.screen {
        case .closed, .list:
            PrimaryButton("Make a routine", symbol: "list.number") { store.send(.buildRoutine) }
                .disabled(!desk.book.canBuildRoutine)
                .accessibilityHint("String the tricks \(cat) knows together and send the take to \(partner.subject)")
                .accessibilityIdentifier("schoolRoutine")
        case .lesson:
            // Next stands in the lesson's own stage, where Now! was.
            EmptyView()
        case .routine(let routine):
            RoutineActions(routine: routine, book: desk.book, partner: partner, store: store)
        case .watching:
            EmptyView()
        }
    }

    @ViewBuilder private func secondary(_ desk: SchoolMachine.Desk) -> some View {
        if case .routine(.tried) = desk.screen {
            SecondaryButton("Change it", style: .quiet) { store.send(.routine(.again)) }
        }
    }

    private func list(_ desk: SchoolMachine.Desk) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if desk.book.known.isEmpty { intro }
            if let take = desk.book.partner {
                Card(warm: true) {
                    VStack(alignment: .leading, spacing: Space.m) {
                        Text("\(partner.sentenceStart) sent a routine")
                            .font(.ourioValue)
                            .foregroundStyle(Ink.text)
                        Text("\(take.landed) of \(take.steps.count) tricks landed.")
                            .font(.ourioCallout)
                            .foregroundStyle(Ink.textSecondary)
                        SecondaryButton("Watch it", symbol: "play.fill") { store.send(.watchPartner) }
                            .accessibilityIdentifier("schoolWatch")
                    }
                }
            }
            ForEach(SchoolTrick.allCases, id: \.self) { trick in
                TrickRow(trick: trick, skill: desk.book.skills[trick], next: desk.book.nextStar(of: trick),
                         teacher: teacher(desk.book.skills[trick]), answer: answer(desk, trick), cat: cat,
                         busy: desk.saving.isBusy, store: store)
            }
            if case .failed = desk.saving {
                ErrorLine("The last star was not saved.")
                RetryButton { store.send(.retrySave) }
            }
            if !desk.book.canBuildRoutine {
                Text("Teach \(cat) one trick first, then string a few together for \(partner.subject).")
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
    }

    private var intro: some View {
        Card(warm: true) {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Teach \(cat) a trick")
                    .font(.ourioValue)
                    .foregroundStyle(Ink.text)
                Text("In a lesson a mark runs along a bar. Tap Now! while it crosses the lit part: three good taps "
                    + "out of five earn a star. A lesson that falls short loses nothing, and stars never go away.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func answer(_ desk: SchoolMachine.Desk, _ trick: SchoolTrick) -> SchoolMachine.Answer? {
        desk.answer?.trick == trick ? desk.answer : nil
    }

    private func teacher(_ skill: TrickSkill?) -> String? {
        guard let skill else { return nil }
        return skill.teacher == viewer ? "Taught by you" : "Taught by \(partner.subject)"
    }

    private func watching(_ take: RoutineTake) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("\(partner.sentenceStartPossessive) routine", symbol: "play.fill")
            TakeLines(take: take)
        }
    }
}

private struct TrickRow: View {
    let trick: SchoolTrick
    let skill: TrickSkill?
    let next: Int?
    let teacher: String?
    let answer: SchoolMachine.Answer?
    let cat: String
    let busy: Bool
    let store: SchoolStore

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.s) {
                HStack(spacing: Space.s) {
                    Text(trick.title)
                        .font(.ourioValue)
                        .foregroundStyle(Ink.text)
                    Spacer()
                    Stars(count: skill?.stars ?? 0)
                }
                status
                HStack(spacing: Space.s) {
                    if skill != nil {
                        PillButton("Ask", symbol: "hand.wave") { store.send(.ask(trick, roll: .random(in: 0..<1))) }
                            .accessibilityIdentifier("schoolAsk-\(trick.rawValue)")
                    }
                    if next != nil {
                        PillButton(skill == nil ? "Teach" : "Practise", symbol: "graduationcap") {
                            store.send(.teach(trick, seed: .random(in: 0...UInt64.max)))
                        }
                        .disabled(busy)
                        .accessibilityIdentifier("schoolTeach-\(trick.rawValue)")
                    }
                }
            }
        }
        .animation(Motion.fade(Motion.quick), value: answer)
    }

    /// "Did something else" shrinks this far to stay on the status line.
    private static let shrinkFloor = 0.75

    /// One line under the title: who taught the trick, or what the cat just did when asked. The answer
    /// takes the teacher's place instead of adding a line, so Ask stays under the thumb for the next ask.
    @ViewBuilder private var status: some View {
        if let answer {
            Text(answer.did ? "\(cat) did it!" : "\(cat) did something else. Ask again?")
                .font(.ourioCaption.weight(.semibold))
                .foregroundStyle(answer.did ? Ink.text : Ink.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(Self.shrinkFloor)
                .id(answer.turn)
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        } else if let teacher {
            Text(teacher)
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(Self.shrinkFloor)
        }
    }
}

private struct Stars: View {
    let count: Int

    var body: some View {
        HStack(spacing: Space.xxs) {
            ForEach(1...TrickSkill.maxStars, id: \.self) { star in
                Image(systemName: star <= count ? "star.fill" : "star")
                    .foregroundStyle(star <= count ? Color.honey : Ink.textTertiary)
            }
        }
        .font(.ourioCallout)
        .accessibilityElement()
        .accessibilityLabel("\(count) of \(TrickSkill.maxStars) stars")
    }
}

/// How a take went, one line a trick.
struct TakeLines: View {
    let take: RoutineTake

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(take.steps.enumerated()), id: \.offset) { _, step in
                    Label(step.trick.title, systemImage: step.landed ? "checkmark.circle.fill" : "moon.zzz.fill")
                        .font(.ourioCallout)
                        .foregroundStyle(step.landed ? Ink.text : Ink.textSecondary)
                        .accessibilityLabel("\(step.trick.title), \(step.landed ? "landed" : "did something else")")
                }
            }
        }
    }
}
