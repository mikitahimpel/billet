import AuthenticationServices
import Design
import FeatureOnboarding
import FeaturePairing
import FeatureShop
import MomentsInterface
import WidgetInterface
import WidgetUI
import SwiftUI
import Transport
import UsInterface
import Wire

/// What ending the pair takes away and leaves, named in the dialogs that ask first.
struct PairStakes {
    /// Nil when this phone has no name for them.
    var partner: String?
    var cat: String
    var coins: Int
    var streakDays: Int

    /// What each partner keeps: the server splits the pair's coins in two, the odd one to one of them.
    var keptCoins: Int { coins / 2 }

    var partnerOrYours: String { partner ?? String(localized: "your partner") }

    var unpairMessage: String {
        let room = streakDays > 0
            ? String(localized:
                "Your shared room closes for both of you: \(cat), your \(streakDays)-day streak and your lists end.")
            : String(localized: "Your shared room closes for both of you: \(cat) and your lists end.")
        let notes = String(localized: "Your notes and photos stay on this phone, in Settings under Past pairs.")
        let keeps = keptCoins > 0
            ? String(localized: "You keep about \(keptCoins) coins and every piece you bought.")
            : String(localized: "You keep every piece you bought.")
        return [room, notes, keeps].joined(separator: " ")
    }

    var blockMessage: String {
        unpairMessage + " "
            + String(localized: "You can't pair with \(partnerOrYours) again until you unblock them in Settings.")
    }
}

/// Each action asks first; a failure says so and leaves everything as it was.
struct PartnerAndAccountSections: View {
    let session: ServerSession
    let stakes: PairStakes
    let pastPairs: PastPairs
    /// Wipes what is saved on this phone, closes Settings and starts the app over.
    var erase: () -> Void

    @Environment(\.startOver) private var startOver
    @Environment(\.authorizationController) private var authorizationController
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var confirming: Action?
    @State private var reporting = false
    @State private var working: Busy?
    @State private var failed = false
    @State private var appleFailed = false
    @State private var reported = false

    private enum Busy {
        case unpair, report, block, deleteAccount
    }

    private enum Action: Identifiable {
        case unpair, block, deleteAccount
        var id: Self { self }
    }

    var body: some View {
        Group {
            if session.isPaired {
                GroupedSection(header: "Partner", footer: reported
                    ? "Thank you. We read every report."
                    : "Unpairing ends the pair for both of you. Blocking also keeps the two of you from pairing "
                        + "again, until you unblock.") {
                    button("Unpair", busy: .unpair, symbol: "person.2.slash.fill", tint: .honey) { confirming = .unpair }
                    button("Report partner", busy: .report, symbol: "flag.fill", tint: .sun) { reporting = true }
                    button("Block partner", busy: .block, symbol: "hand.raised.fill", tint: .coral, destructive: true) {
                        confirming = .block
                    }
                    pastAndBlocked
                }
            } else {
                GroupedSection(header: "Partner",
                               footer: "Past pairs keeps the notes and photos of a pair that ended, on this phone only.") {
                    pastAndBlocked
                }
            }
            GroupedSection(header: "Delete account",
                           footer: "Removes your account and what you sent from the server, and takes this phone back to the start."
                               + (paysForPlus ? " Apple keeps billing Ourio Plus until you cancel it in Manage subscription." : "")) {
                if paysForPlus {
                    Link(destination: PlusLinks.manage) {
                        Row("Manage subscription", symbol: "shippingbox.fill", tint: .honey) { RowChevron() }
                    }
                }
                button("Delete account", busy: .deleteAccount, symbol: "person.crop.circle.badge.minus", tint: .coral, destructive: true) {
                    confirming = .deleteAccount
                }
            }
        }
        .disabled(working != nil)
        .confirmationDialog(title, isPresented: isConfirming, titleVisibility: .visible, presenting: confirming) { action in
            Button(label(action), role: .destructive) { run(action) }
            Button("Cancel", role: .cancel) {}
        } message: { action in
            Text(message(action))
        }
        .confirmationDialog("Report your partner", isPresented: $reporting, titleVisibility: .visible) {
            ForEach(ReportReason.allCases, id: \.self) { reason in
                Button(reason.title) { report(reason) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("What happened?")
        }
        .alert(appleFailed ? "Apple didn't confirm" : "That didn't work", isPresented: showingFailure) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appleFailed
                 ? "Nothing was deleted. Try again in a moment."
                 : "The server didn't answer. Nothing changed; try again in a moment.")
        }
    }

    @ViewBuilder private var pastAndBlocked: some View {
        NavigationLink { PastPairsView(pastPairs: pastPairs).expandsSheet() } label: {
            Row("Past pairs", symbol: "archivebox.fill", tint: UsTint.blush.color) { RowChevron() }
        }
        .buttonStyle(RowButtonStyle())
        NavigationLink {
            BlockedPeopleView(model: BlockedListModel(api: session.api)).expandsSheet()
        } label: {
            Row("Blocked", symbol: "hand.raised.fill", tint: UsTint.coral.color) { RowChevron() }
        }
        .buttonStyle(RowButtonStyle())
    }

    private func button(
        _ title: String, busy: Busy, symbol: String, tint: UsTint, destructive: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Row(title, symbol: symbol, tint: tint.color, destructive: destructive) {
                if working == busy { ProgressView() }
            }
        }
        .buttonStyle(PressScaleStyle())
    }

    private var showingFailure: Binding<Bool> {
        Binding(get: { failed || appleFailed }, set: { if !$0 { failed = false; appleFailed = false } })
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } })
    }

    private var title: String {
        switch confirming {
        case .unpair: String(localized: "Unpair from \(stakes.partnerOrYours)?")
        case .block: String(localized: "Block \(stakes.partnerOrYours)?")
        case .deleteAccount: "Delete your account?"
        case nil: ""
        }
    }

    private func label(_ action: Action) -> String {
        switch action {
        case .unpair: "Unpair"
        case .block: "Block"
        case .deleteAccount: "Delete account"
        }
    }

    private func message(_ action: Action) -> String {
        switch action {
        case .unpair: stakes.unpairMessage + " " + String(localized: "You can pair again with a new code.")
        case .block: stakes.blockMessage
        case .deleteAccount:
            "Your account and what you sent are deleted from the server, your partner is unpaired, and "
                + "everything on this phone is erased. If you signed in with Apple, Apple asks you once more, "
                + "and Ourio's access to your Apple ID ends. This can't be undone."
                + (paysForPlus ? " Deleting doesn't cancel Ourio Plus: Apple bills it until you cancel." : "")
        }
    }

    /// The caller's own subscription, which Apple bills whether or not the account is there.
    private var paysForPlus: Bool {
        if case .mine = plus?.state { true } else { false }
    }

    private static func busy(for action: Action) -> Busy {
        switch action {
        case .unpair: .unpair
        case .block: .block
        case .deleteAccount: .deleteAccount
        }
    }

    private func run(_ action: Action) {
        Task {
            working = Self.busy(for: action)
            defer { working = nil }
            do {
                switch action {
                case .unpair: try await session.unpair()
                case .block: try await session.blockPartner()
                case .deleteAccount:
                    var code: String?
                    if try await session.isAppleLinked() {
                        code = try await AppleAuthorizationCode.fresh(using: authorizationController)
                    }
                    try await session.deleteAccount(appleAuthorizationCode: code)
                    erase()
                    startOver()
                }
            } catch let failure as AppleAuthorizationCode.Failure {
                appleFailed = failure == .failed
            } catch {
                failed = true
            }
        }
    }

    private func report(_ reason: ReportReason) {
        Task {
            working = .report
            defer { working = nil }
            do {
                try await session.reportPartner(reason, details: nil)
                reported = true
            } catch {
                failed = true
            }
        }
    }
}

extension ReportReason {
    var title: String {
        switch self {
        case .harassment: "Harassment"
        case .inappropriate: "Inappropriate content"
        case .unsafe: "I don't feel safe"
        case .spam: "Spam"
        case .other: "Something else"
        }
    }
}
