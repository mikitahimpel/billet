import Design
import DrawInterface
import SwiftUI

/// Offers notifications on Home right after the partner did something for you. The system dialog comes only after
/// "Turn on" (`PushPrimerMachine`).
struct PushPrimerCard: View {
    let offer: PushPrimerMachine.Offer
    let cat: String
    /// The cat's coat avatar.
    let avatar: String
    let turnOn: () -> Void
    let notNow: () -> Void
    @Environment(\.haptics) private var haptics
    @ScaledMetric(relativeTo: .headline) private var catSide: CGFloat = 48

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.m) {
                HStack(alignment: .top, spacing: Space.m) {
                    portrait
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(Self.title(offer))
                            .font(.ourioHeadline)
                            .foregroundStyle(Ink.text)
                        Text(Self.text(offer, cat: cat))
                            .font(.ourioCallout)
                            .foregroundStyle(Ink.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                HStack(spacing: Space.m) {
                    SecondaryButton("Not now", fullWidth: false, style: .quiet) {
                        haptics.play(.selection)
                        notNow()
                    }
                    .accessibilityIdentifier("pushPrimer.notNow")
                    PrimaryButton("Turn on", symbol: "bell.fill", action: turnOn)
                        .accessibilityIdentifier("pushPrimer.turnOn")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pushPrimer")
    }

    private var portrait: some View {
        Group {
            if let image = UIImage(named: avatar) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "cat.fill")
                    .font(.ourioTitle)
                    .foregroundStyle(Color.honey)
            }
        }
        .frame(width: catSide, height: catSide)
        .clipShape(.circle)
        .overlay(alignment: .topTrailing) { SymbolBadge(symbol: "bell.fill") }
        .accessibilityHidden(true)
    }

    static func title(_ offer: PushPrimerMachine.Offer) -> String {
        "Hear from \(offer.partner) right away"
    }

    static func text(_ offer: PushPrimerMachine.Offer, cat: String) -> String {
        let reason = switch offer.reason {
        case .cared(let deed): "\(deed)."
        case .sent: "\(offer.partnerAtStart) just sent you something."
        }
        return "\(reason) Turn on notifications to know when they do something for you, and when \(cat) misses you."
    }
}
