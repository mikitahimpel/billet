#if DEBUG || LABS_YES
import BilletKit
import Design
import FeatureShop
import Foundation
import SwiftUI
import Transport
import Wire

/// Labs → Ourio Plus: gives this account Plus through the dev server's mock App Store (`POST /v1/plus/mock`), so the
/// pair can feel parcels, the collection and the perks with nothing bought. Another server refuses it.
nonisolated enum LabsPlusMachine: Machine {
    enum Action: Equatable, Sendable, CaseIterable {
        /// A year of Plus at once: its first parcel arrives now.
        case year
        /// The year's free week: Plus is on, no parcel.
        case freeWeek
        /// The next paid period: a parcel, or the first one after the free week.
        case renew
        /// Plus ends; what was chosen or placed stays.
        case end

        var kind: MockPlusRequest.Kind {
            switch self {
            case .year: .subscribe
            case .freeWeek: .trial
            case .renew: .renew
            case .end: .expire
            }
        }

        var title: String {
            switch self {
            case .year: "Try Plus for a year"
            case .freeWeek: "Start the free week"
            case .renew: "Next payment"
            case .end: "End Plus"
            }
        }

        var symbol: String {
            switch self {
            case .year: "shippingbox.fill"
            case .freeWeek: "gift.fill"
            case .renew: "arrow.clockwise"
            case .end: "stop.circle"
            }
        }

        /// Starts a new mock subscription rather than acting on the one this phone has.
        var starts: Bool {
            switch self {
            case .year, .freeWeek: true
            case .renew, .end: false
            }
        }
    }

    enum Failure: Equatable, Sendable {
        /// A 404: not the dev server, no Plus started here yet, or a declared 13-17 account.
        case notHere
        case unreachable
        case refused
    }

    enum State: Equatable, Sendable {
        case idle
        case working(Action)
        case done(Action)
        case failed(Failure)
    }

    enum Event: Equatable, Sendable {
        case tapped(Action)
        case finished
        case failed(Failure)
    }

    enum Output: Equatable, Sendable {
        case run(Action)
    }

    static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
        switch (state, event) {
        case (.idle, .tapped(let action)), (.done, .tapped(let action)), (.failed, .tapped(let action)):
            return (.working(action), [.run(action)])
        case (.working(let action), .finished):
            return (.done(action), [])
        case (.working, .failed(let failure)):
            return (.failed(failure), [])
        case (.working, .tapped),
            (.idle, .finished), (.idle, .failed),
            (.done, .finished), (.done, .failed),
            (.failed, .finished), (.failed, .failed):
            return (state, [])
        }
    }

    static func failure(_ error: TransportError) -> Failure {
        switch error {
        case .api(.notFound): .notHere
        case .api(.unavailable), .network, .status, .maintenance: .unreachable
        case .api(.unauthorized), .api(.invalidPurchase), .api(.invalidRequest), .api(.invalidInvite),
             .api(.alreadyPaired), .api(.appleIdInUse), .api(.inkNotOwned), .api(.postageNotOwned),
             .api(.notEnoughCoins), .api(.alreadyOwned), .api(.collectionIncomplete), .api(.giftTaken),
             .api(.bonusTaken), .api(.catNotAdopted), .api(.streakNotRestorable), .api(.subscriptionTaken),
             .api(.parcelOpened), .api(.priceChanged), .api(.layoutRefused), .encoding, .decoding:
            .refused
        }
    }

    static func message(_ failure: Failure) -> String {
        switch failure {
        case .notHere:
            "Only the dev server's mock store gives Plus, and only after Try or Free week on this phone."
        case .unreachable: "Couldn't reach the server. Try again in a moment."
        case .refused: "The server refused it."
        }
    }

    /// A mock transaction id the server accepts (`mock-…`, at most 64 after the prefix).
    static func newTransactionID() -> String { "mock-labs-plus-\(UUID().uuidString)" }
}

/// The rows Labs shows for Plus. Each phone keeps its own mock subscription, so either partner can start one.
struct LabsPlusRows: View {
    let plus: PlusModel
    @State private var store: Store<LabsPlusMachine>
    @AppStorage(Self.transactionKey) private var transaction = ""

    private static let transactionKey = "labs.plus.transaction"

    init(plus: PlusModel, purchases: PurchasesClient) {
        self.plus = plus
        _store = State(initialValue: Store(initial: .idle) { output in
            switch output {
            case .run(let action):
                let id = await MainActor.run {
                    let defaults = UserDefaults.standard
                    if action.starts { defaults.set(LabsPlusMachine.newTransactionID(), forKey: Self.transactionKey) }
                    return defaults.string(forKey: Self.transactionKey) ?? ""
                }
                guard !id.isEmpty else { return .failed(.notHere) }
                let request = MockPlusRequest(plan: .yearly, transactionId: id, kind: action.kind)
                do throws(TransportError) {
                    _ = try await purchases.mockPlus(request)
                } catch {
                    return .failed(LabsPlusMachine.failure(error))
                }
                await MainActor.run { plus.reload() }
                return .finished
            }
        })
    }

    var body: some View {
        Row("Ourio Plus", detail: detail, symbol: "shippingbox.fill", tint: Color.honey) {
            if case .working = store.state { ProgressView() }
        }
        ForEach(LabsPlusMachine.Action.allCases, id: \.self) { action in
            Button { store.send(.tapped(action)) } label: {
                Row(action.title, symbol: action.symbol, tint: Color.honey) { EmptyView() }
            }
            .buttonStyle(PressScaleStyle())
            .disabled(isWorking || (!action.starts && transaction.isEmpty))
            .accessibilityIdentifier("labsPlus-\(action)")
        }
        if case .failed(let failure) = store.state {
            ErrorLine(LabsPlusMachine.message(failure))
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.s)
        }
    }

    private var isWorking: Bool {
        if case .working = store.state { true } else { false }
    }

    private var detail: String {
        switch store.state {
        case .idle, .failed: plus.hasPlus ? "On for this pair" : "Off for this pair"
        case .working(let action): "\(action.title)…"
        case .done(let action): "\(action.title): done"
        }
    }
}
#endif
