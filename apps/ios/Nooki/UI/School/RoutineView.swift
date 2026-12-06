import Design
import FeatureSchool
import ProfileInterface
import SchoolInterface
import SwiftUI

/// A routine being picked, tried in the room and sent to the partner as it went.
struct RoutineView: View {
    let routine: RoutineMachine.State
    let book: SchoolBook
    let cat: String
    let partner: PartnerWords
    let store: SchoolStore

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("A routine for \(partner.subject)", symbol: "list.number")
            switch routine {
            case .picking(let picks): picking(picks)
            case .tried(let take):
                TakeLines(take: take)
            case .sending(let take):
                TakeLines(take: take)
            case .failed(let take):
                TakeLines(take: take)
                ErrorLine("It was not sent.")
                RetryButton { store.send(.routine(.send)) }
            case .sent(let take):
                TakeLines(take: take)
                Text("Sent. \(partner.sentenceStart) will see \(cat) do it just like this.")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
        .haptic(trigger: routine) { old, new in Self.haptic(from: old, to: new) }
    }

    /// Five picked tricks, "Sit → Paw → Spin → Roll over → High five", fill two lines on an SE.
    private static let picksLines = 2
    /// Picks too long for their two lines shrink this far before they are cut.
    private static let shrinkFloor = 0.75

    /// A pick or an undo is a selection; a take that reaches the partner is a success, one that doesn't a
    /// miss. Try it and Send are `PrimaryButton`s, which play their own.
    private static func haptic(from old: RoutineMachine.State, to new: RoutineMachine.State) -> Haptic? {
        if case .picking(let before) = old, case .picking(let after) = new {
            return before == after ? nil : .selection
        }
        guard case .sending = old else { return nil }
        switch new {
        case .sent: return .success
        case .failed: return .wrong
        case .picking, .tried, .sending: return nil
        }
    }

    /// The picks line keeps two lines of room and Undo is always there, so the tricks under the line and
    /// beside Undo stay put while they are tapped.
    @ViewBuilder private func picking(_ picks: [SchoolTrick]) -> some View {
        Text(picks.isEmpty ? "Pick three to five tricks, in order." : picks.map(\.title).joined(separator: " → "))
            .font(.ourioCallout)
            .foregroundStyle(picks.isEmpty ? Ink.textSecondary : Ink.text)
            .lineLimit(Self.picksLines, reservesSpace: true)
            .minimumScaleFactor(Self.shrinkFloor)
            .accessibilityIdentifier("schoolPicks")
        FlowRow(spacing: Space.s) {
            ForEach(book.known, id: \.self) { trick in
                PillButton(trick.title, symbol: "plus") { store.send(.routine(.pick(trick))) }
                    .disabled(picks.count >= RoutineTake.length.upperBound)
                    .accessibilityIdentifier("schoolPick-\(trick.rawValue)")
            }
            PillButton("Undo", symbol: "delete.backward") { store.send(.routine(.removeLast)) }
                .disabled(picks.isEmpty)
        }
    }
}

/// A routine's step actions, pinned at the bottom of the school sheet.
struct RoutineActions: View {
    let routine: RoutineMachine.State
    let book: SchoolBook
    let partner: PartnerWords
    let store: SchoolStore

    var body: some View {
        switch routine {
        case .picking(let picks):
            PrimaryButton("Try it", symbol: "play.fill") {
                let stars = Dictionary(uniqueKeysWithValues: book.skills.map { ($0.key, $0.value.stars) })
                store.send(.routine(.tryIt(rolls: picks.map { _ in .random(in: 0..<1) }, stars: stars, at: .now)))
            }
            .disabled(!RoutineTake.length.contains(picks.count))
            .accessibilityIdentifier("schoolTry")
        case .tried:
            PrimaryButton("Send to \(partner.subject)", symbol: "paperplane.fill") { store.send(.routine(.send)) }
                .accessibilityIdentifier("schoolSend")
        case .sending:
            PrimaryButton("Sending…", symbol: "paperplane.fill") {}
                .disabled(true)
        case .failed, .sent:
            EmptyView()
        }
    }
}
