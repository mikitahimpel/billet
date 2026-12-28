import Design
import FeaturePairing
import SwiftUI
import UsInterface
import Wire

/// Whom this account blocked, with a way to let each one pair with it again. Unblocking asks first.
struct BlockedPeopleView: View {
    @State var model: BlockedListModel

    @State private var confirming: BlockedPerson?
    @State private var unblocked = 0
    @State private var unblockFailed = 0

    var body: some View {
        Page {
            switch model.state {
            case .loading:
                Placeholder(.rows(1, header: "Blocked"))
            case .unavailable:
                EmptyState(symbol: "wifi.slash", title: "Can't load who you blocked",
                           text: "Ourio can't reach its server right now.") {
                    RetryButton { model.retry() }
                }
            case .loaded(let people, _, _) where people.isEmpty:
                EmptyState(symbol: "hand.raised", title: "No one blocked",
                           text: "If you block a partner, they show here, and you can unblock them.") {}
            case .loaded(let people, let unblocking, let failed):
                GroupedSection(header: "Blocked", footer: failed
                    ? "That didn't work. Nothing changed; try again in a moment."
                    : "Unblocking lets the two of you pair again with a new code. It doesn't pair you.") {
                    ForEach(people) { person in
                        Button { confirming = person } label: {
                            Row(name(of: person), detail: since(person), symbol: "hand.raised.fill",
                                tint: UsTint.coral.color) {
                                if unblocking == person.userId {
                                    ProgressView()
                                } else {
                                    Text("Unblock").font(.ourioCallout).foregroundStyle(Ink.accentText)
                                }
                            }
                        }
                        .buttonStyle(PressScaleStyle())
                        .disabled(unblocking != nil)
                    }
                }
            }
        }
        .navigationTitle("Blocked")
        .task { model.appeared() }
        .haptic(.success, trigger: unblocked)
        .haptic(.wrong, trigger: unblockFailed)
        .onChange(of: model.state) { old, new in
            guard case .loaded(let before, _?, _) = old, case .loaded(let after, nil, let failed) = new else { return }
            if failed { unblockFailed += 1 }
            if after.count < before.count { unblocked += 1 }
        }
        .confirmationDialog(confirmTitle, isPresented: isConfirming, titleVisibility: .visible,
                            presenting: confirming) { person in
            Button("Unblock") { model.unblock(person.userId) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("You'll be able to pair again if one of you sends a new code.").font(.ourioBody)
        }
    }

    private var confirmTitle: String {
        guard let confirming else { return "" }
        guard let name = confirming.displayName else { return String(localized: "Unblock your former partner?") }
        return String(localized: "Unblock \(name)?")
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })
    }

    private func name(of person: BlockedPerson) -> String {
        person.displayName ?? String(localized: "Your former partner")
    }

    private func since(_ person: BlockedPerson) -> String {
        let date = Date(timeIntervalSince1970: Double(person.at) / 1000)
        return String(localized: "Blocked \(date.formatted(date: .abbreviated, time: .omitted))")
    }
}
