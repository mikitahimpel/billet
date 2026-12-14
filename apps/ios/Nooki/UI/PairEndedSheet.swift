import Design
import FeatureUs
import SwiftUI
import UsInterface
import Wire

extension PairEnded: @retroactive Identifiable {
    public var id: Int { at }
}

/// Tells the partner who didn't end the pair that it ended, once: what went, what stayed on this phone and what they
/// keep. A block reads the same as an unpair.
struct PairEndedSheet: View {
    let notice: PairEnded
    let kept: KeptShare?
    /// True to invite someone new.
    var done: (_ invite: Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        BilletSheet(title, size: .fit) {
            VStack(spacing: Space.l) {
                UsIcon(glyph: .init(symbol: "heart.slash.fill", tint: .blush), size: Size.button)
                Text(message)
                    .font(.ourioBody)
                    .foregroundStyle(Ink.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        } primary: {
            PrimaryButton("Invite someone") { close(invite: true) }
        } secondary: {
            SecondaryButton("OK", style: .quiet) { close(invite: false) }
        }
    }

    private var title: String {
        switch notice.reason {
        case .partnerUnpaired: String(localized: "Your partner ended your pair")
        case .partnerDeletedAccount: String(localized: "Your partner deleted their account")
        }
    }

    private var message: String {
        let room = String(localized: "Your shared room is closed.")
        let notes = String(localized: "Your notes and photos stay on this phone, in Settings under Past pairs.")
        guard let kept, kept.coins + kept.pieces > 0 else { return [room, notes].joined(separator: " ") }
        let keeps = String(localized: "You keep \(kept.coins) coins and your pieces for your next pair.")
        return [room, notes, keeps].joined(separator: " ")
    }

    private func close(invite: Bool) {
        done(invite)
        dismiss()
    }
}
