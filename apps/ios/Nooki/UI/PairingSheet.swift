import FeatureShop
import FeatureUs
import FeatureOnboarding
import FeaturePairing
import ProfileInterface
import SwiftUI
import Design
import Wire

/// Whoever shows the code waits here while `ServerSession.watchPair` checks whether it was claimed.
struct PairingSheet: View {
    let model: PairingModel
    /// The server the app is built for, whose invite link the partner opens.
    let server: URL
    /// The code from an invite link.
    var prefill = ""
    /// Called once when the pairing is done and the user taps Done.
    var finished: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.eventReporter) private var eventReporter
    @State private var code = ""
    @State private var typedCode = ""
    @State private var typedLookalike = false
    @State private var pasteMissed = false
    @State private var confirmingJoin = false
    @FocusState private var typing: Bool

    var body: some View {
        BilletSheet("Pair with your partner", alignment: alignment) {
            VStack(spacing: Space.l + 2) {
                content
            }
        }
        // Closing gives up on a code still being made or claimed. A shown invite stays out: the partner may already
        // have its link, and a new code would replace it on the server.
        .onDisappear { if givesUpOnClose { model.cancel() } }
        .interactiveDismissDisabled(isPaired)
        .onAppear { if code.isEmpty { code = InviteCode.cleaned(prefill) } }
        // The server already has a partner for this account; there is nothing to pair, so the sheet closes.
        .onChange(of: model.state) { _, state in
            guard case .choosing(failure: .alreadyPaired?, _) = state else { return }
            finished()
            dismiss()
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .choosing(let failure, _):
            if let failure {
                Text(failure.message)
                    .font(.ourioCallout)
                    .foregroundStyle(ShopInk.coral)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            showCard
            enterCard
        case .creating, .claiming:
            ProgressView()
                .controlSize(.large)
                .tint(Ink.accentText)
                .frame(maxWidth: .infinity, minHeight: 260)
        case .waiting(let code, let expiresAt, _, _):
            waitingCard(code: code, expiresAt: expiresAt)
        case .paired:
            pairedCard
        }
    }

    private var showCard: some View {
        card {
            UsIcon(glyph: .init(symbol: "qrcode", tint: .honey), size: 52)
            Text("Show my code")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
            Text("Send your partner a link that opens Ourio, or read them the code.")
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                typing = false
                model.createInvite()
            } label: {
                Text("Get a code").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private var enterCard: some View {
        card {
            UsIcon(glyph: .init(symbol: "keyboard", tint: .blush), size: 52)
            Text("I have their code")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
            VStack(spacing: Space.s) {
                codeField
                // Wraps rather than cut off when the keyboard leaves the sheet little height.
                codeStatus.fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Space.m) {
                PasteCapsuleButton(String.self) { texts in
                    Task { @MainActor in
                        code = InviteInput.pasted(texts.first ?? "")
                        pasteMissed = code.isEmpty
                        typedLookalike = false
                    }
                }
                Button("Pair", action: submit)
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(InviteCode.parsed(code) == nil)
                    // On the button, so the popover it becomes on a sheet points at the tap.
                    .confirmationDialog(JoinNotice.title, isPresented: $confirmingJoin, titleVisibility: .visible) {
                        Button("Pair", action: join)
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text(JoinNotice.message(catName: CatProfile.name())).font(.ourioBody)
                    }
            }
            .padding(.top, Space.s)
        }
    }

    private var codeField: some View {
        Field("K7QM4 R2XHP", text: $typedCode, font: .system(.title2, design: .monospaced, weight: .semibold))
            .multilineTextAlignment(.center)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            // Latin letters and digits whatever keyboard the phone has open.
            .keyboardType(.asciiCapable)
            .focused($typing)
            .submitLabel(.join)
            .onSubmit(submit)
            .accessibilityLabel("Invite code")
            // A focused field doesn't redraw from a binding that rewrites what was typed, so the field keeps its own
            // text and is set back to the grouped code after each edit.
            .onChange(of: typedCode) { _, typed in
                guard typed != InviteCode.grouped(code) else { return }
                let entry = InviteInput.Entry(typed)
                code = entry.code
                pasteMissed = entry.isMessageWithoutCode
                typedLookalike = entry.droppedLookalike
                typedCode = InviteCode.grouped(entry.code)
            }
            .onChange(of: code, initial: true) { _, code in
                if typedCode != InviteCode.grouped(code) { typedCode = InviteCode.grouped(code) }
            }
    }

    /// One line under the field: what went wrong, or else what a code looks like. They never stack.
    @ViewBuilder private var codeStatus: some View {
        if pasteMissed {
            ErrorLine(String(localized: "There's no code in what you copied. Copy your partner's message again."))
        } else if typedLookalike {
            ErrorLine(InviteInput.lookalikeHint)
        } else {
            Text(InviteInput.rule)
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private func waitingCard(code: String, expiresAt: Int) -> some View {
        card {
            Text("Your code")
                .font(.ourioHeadline)
                .foregroundStyle(Ink.textSecondary)
            Text(PairingCopy.spaced(code))
                .font(.system(.largeTitle, design: .monospaced, weight: .bold))
                .foregroundStyle(Ink.text)
                .textSelection(.enabled)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(PairingCopy.expiry(expiresAt: expiresAt, now: context.date))
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.textSecondary)
                    .monospacedDigit()
            }
            HStack(spacing: Space.s) {
                ProgressView().tint(Ink.accentText)
                Text("Waiting for your partner…")
                    .font(.ourioCallout)
                    .foregroundStyle(Ink.text)
            }
            .padding(.top, Space.xs)
            Button {
                InviteShareSheet.present(PairingCopy.invite(code: code, server: server)) { channel in
                    eventReporter(.inviteShared, detail: channel.rawValue)
                }
            } label: {
                Label("Send the link", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SecondaryButtonStyle())
            SecondaryButton(String(localized: "I have their code instead"), style: .quiet) { model.cancel() }
        }
    }

    private var pairedCard: some View {
        card {
            UsIcon(glyph: .init(symbol: "heart.fill", tint: .blush), size: 64)
                .symbolEffect(.bounce, options: .nonRepeating)
            Text("You're paired!")
                .font(.ourioTitle)
                .foregroundStyle(Ink.text)
            Text("Notes you pin now reach your partner's Ourio.")
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
                .multilineTextAlignment(.center)
            DeliveryNotice(partner: "your partner")
            Button {
                finished()
                dismiss()
            } label: {
                Text("Done").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: Space.m, content: content)
            .padding(CardMetrics.padding)
            .frame(maxWidth: .infinity)
            .cardSurface()
    }

    /// The two cards to choose from start at the top; a single card, waiting or done, sits centred.
    private var alignment: SheetAlignment {
        switch model.state {
        case .choosing: .top
        case .creating, .claiming, .waiting, .paired: .center
        }
    }

    private var isPaired: Bool {
        if case .paired = model.state { true } else { false }
    }

    private var givesUpOnClose: Bool {
        switch model.state {
        case .creating, .claiming: true
        case .choosing, .waiting, .paired: false
        }
    }

    /// Asks first: joining from Home means this phone has a cat of its own, and the pair takes the inviter's.
    private func submit() {
        guard InviteCode.parsed(code) != nil else { return }
        typing = false
        confirmingJoin = true
    }

    private func join() {
        model.submit(code: code)
    }
}

/// What joining a partner does to what this phone has alone (the owner's choice on #1145): the inviter's cat becomes
/// the pair's, this phone's waits for the pair to end, and its notes and photos stay here.
enum JoinNotice {
    static let title = String(localized: "You'll share your partner's cat")

    static func message(catName: String) -> String {
        String(localized: "\(catName) stays on this phone and comes back if you ever unpair. ")
            + String(localized: "Notes and photos you made alone stay here too, in Settings under Past pairs.")
    }
}

/// The words the pairing sheet uses, kept apart so they can be tested.
enum PairingCopy {
    /// Messages and Mail turn the link into a tap that opens Ourio; the code is there for typing it in.
    static func invite(code: String, server: URL) -> String {
        "Join me in Ourio! \(InviteCode(code).link(on: server).absoluteString) or enter my code: \(code)"
    }

    static func spaced(_ code: String) -> String { InviteCode.grouped(code) }

    /// "Expires in 24 h" while an hour or more is left, counted in whole hours rounded up; then minutes and seconds,
    /// "Expires in 9:41"; then that it has expired. `expiresAt` is epoch milliseconds.
    static func expiry(expiresAt: Int, now: Date) -> String {
        let seconds = Int((Double(expiresAt) / 1000 - now.timeIntervalSince1970).rounded(.down))
        guard seconds > 0 else { return "This code has expired" }
        if seconds >= 3600 { return "Expires in \((seconds + 3599) / 3600) h" }
        return "Expires in \(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}
