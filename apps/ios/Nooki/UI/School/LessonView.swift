import Design
import FeatureSchool
import SchoolInterface
import SwiftUI

/// One lesson: the cue runs along a bar, and a tap while it crosses a lit part is a hit.
struct LessonView: View {
    let lesson: LessonMachine.State
    let cat: String
    let saving: SchoolMachine.Saving
    let store: SchoolStore

    private var run: LessonMachine.Run { lesson.run }

    /// The cue bar over its button. Every outcome of a round takes at least this much room, so the sheet
    /// keeps its height and Next lands where Now! was.
    @ScaledMetric(relativeTo: .body) private var stageHeight: CGFloat = Size.pill + Space.m + Size.button
    /// "Round 3 of 5. 2 of 3 good ones." stays one line; at large text it shrinks this far first.
    private static let shrinkFloor = 0.75

    var body: some View {
        content
            .haptic(trigger: lesson) { _, lesson in Self.haptic(lesson) }
    }

    /// A good tap is a commit, a miss is felt as one, and a star is a success.
    private static func haptic(_ lesson: LessonMachine.State) -> Haptic? {
        switch lesson {
        case .judged(_, let hit): hit ? .confirm : .wrong
        case .passed: .success
        case .cue, .missed: nil
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("\(run.plan.trick.title), star \(run.plan.star)", symbol: "graduationcap")
            Text("Round \(run.round + 1) of \(run.plan.rounds.count). \(run.hits) of \(run.plan.needed) good ones.")
                .font(.ourioCallout)
                .monospacedDigit()
                .foregroundStyle(Ink.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(Self.shrinkFloor)
            stage
                .frame(maxWidth: .infinity, minHeight: stageHeight, alignment: .topLeading)
        }
    }

    @ViewBuilder private var stage: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            switch lesson {
            case .cue(let run):
                CueBar(round: run.current, taps: run.taps.count, store: store)
                    .id(run.round)
            case .judged(_, let hit):
                Text(hit ? "Yes! \(cat) did it." : "\(cat) had other plans.")
                    .font(.ourioValue)
                    .foregroundStyle(Ink.text)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.shrinkFloor)
                    .frame(minHeight: Size.pill, alignment: .leading)
                PrimaryButton("Next", symbol: "arrow.forward") { store.send(.lesson(.next)) }
                    .accessibilityIdentifier("schoolNext")
            case .passed:
                HStack(spacing: Space.m) {
                    Image(systemName: "star.fill")
                        .font(.ourioTitle)
                        .foregroundStyle(Color.honey)
                        .symbolEffect(.bounce, options: .nonRepeating, value: run.plan.star)
                        .accessibilityHidden(true)
                    Text("\(cat) earned star \(run.plan.star) for \(run.plan.trick.title).")
                        .font(.ourioValue)
                        .foregroundStyle(Ink.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if case .failed = saving {
                    ErrorLine("The star was not saved.")
                    RetryButton { store.send(.retrySave) }
                }
            case .missed:
                Text("Not this time. Nothing is lost: \(cat) can practise whenever you like.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.text)
            }
        }
    }
}

/// The running cue of one round and its button. The round ends itself when the cue reaches the end.
private struct CueBar: View {
    let round: LessonPlan.Round
    let taps: Int
    let store: SchoolStore

    @State private var began = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func progress(_ now: Date) -> Double { min(1, max(0, now.timeIntervalSince(began) / round.seconds)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            TimelineView(.animation) { timeline in
                let at = progress(timeline.date)
                Canvas { context, size in
                    let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerSize: CGSize(width: size.height / 2, height: size.height / 2))
                    context.fill(track, with: .color(Ink.well))
                    for (index, window) in round.windows.enumerated() {
                        let lit = CGRect(x: size.width * window.lowerBound, y: 0, width: size.width * (window.upperBound - window.lowerBound), height: size.height)
                        context.fill(Path(lit), with: .color(index < taps ? Color.honeyDeep : Color.sage))
                    }
                    let mark = CGRect(x: size.width * at - size.height / 4, y: 0, width: size.height / 2, height: size.height)
                    context.fill(Path(ellipseIn: mark), with: .color(Ink.text))
                }
                .frame(height: Size.pill)
                .clipShape(.capsule)
            }
            .accessibilityHidden(true)
            PrimaryButton(round.windows.count > 1 ? "Now! (\(taps + 1) of \(round.windows.count))" : "Now!", symbol: "hand.tap") {
                store.send(.lesson(.tapped(progress(.now))))
            }
            .accessibilityHint("Tap while the mark crosses the lit part of the bar")
            .accessibilityIdentifier("schoolTap")
        }
        .task {
            began = .now
            try? await Task.sleep(for: .seconds(round.seconds))
            guard !Task.isCancelled else { return }
            store.send(.lesson(.cueEnded))
        }
    }
}
