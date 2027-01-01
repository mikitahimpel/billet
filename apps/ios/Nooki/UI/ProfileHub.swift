import MomentsInterface
import WidgetInterface
import WidgetUI
import ProfileInterface
import SwiftUI
import Design
import UsInterface

struct ProfileHub: View {
    let state: HomeState
    var erase: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(ServerSession.self) private var session: ServerSession?
    @State private var pairing = false

    private var canInvite: Bool {
        guard let session else { return false }
        return !session.isPaired && session.signIn.state == .signedIn
    }

    var body: some View {
        // As tall as its couple and two rows; the pages pushed from it take the sheet to full height.
        BilletSheet("Profile", size: .fit) {
            VStack(alignment: .leading, spacing: Space.section) {
                couple
                GroupedSection {
                    NavigationLink { ProfileEditor(profile: state.profile).expandsSheet() } label: {
                        Row("Edit profile", symbol: "person.2.fill", tint: UsTint.sky.color) { RowChevron() }
                    }
                    if canInvite {
                        Button { pairing = true } label: {
                            Row("Invite your partner", symbol: "heart.circle.fill", tint: UsTint.blush.color) {
                                RowChevron()
                            }
                        }
                    } else if session?.isPaired == true {
                        Row("Paired with your partner", symbol: "heart.fill", tint: UsTint.blush.color)
                    }
                    NavigationLink {
                        SettingsView(state: state) {
                            dismiss()
                            erase()
                        }
                        .expandsSheet()
                    } label: {
                        Row("Settings", symbol: "gearshape.fill", tint: UsTint.lilac.color) { RowChevron() }
                    }
                }
                .buttonStyle(RowButtonStyle())
            }
        }
        .sheet(isPresented: $pairing) {
            if let session {
                PairingSheet(model: session.pairing, server: session.baseURL) { session.pairingFinished() }
            }
        }
    }

    private var couple: some View {
        VStack(spacing: Space.m) {
            HStack(spacing: -14) {
                Monogram(partner: state.partners.0, profile: state.profile, size: 88)
                Monogram(partner: state.partners.1, profile: state.profile, size: 88)
            }
            .overlay(alignment: .bottom) {
                Image(systemName: "heart.fill")
                    .font(.ourioMicro)
                    .foregroundStyle(Ink.heroInk)
                    .frame(width: 30, height: 30)
                    .background(.honeyGradient, in: .circle)
                    .overlay(Circle().strokeBorder(Ink.screen, lineWidth: 2))
                    .offset(y: 8)
            }
            .padding(.bottom, Space.s)
            VStack(spacing: Space.xs) {
                Text("\(state.profile.name(of: state.partners.0)) & \(state.profile.name(of: state.partners.1))")
                    .font(.ourioTitle)
                    .foregroundStyle(Ink.text)
                    // Two names at the largest text take two lines rather than losing the second one's end.
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Couple.dayLine(state.daysTogether))
                    .font(.ourioCaption)
                    .foregroundStyle(Ink.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.l)
        .accessibilityElement(children: .combine)
    }
}
