import Design
import SwiftUI
import Wire

#if canImport(UIKit)

  extension OnboardingView {
    // MARK: Pieces

    func form<Content: View>(
      say: String? = nil, subtitle: String?, @ViewBuilder content: () -> Content
    ) -> some View {
      ScrollView {
        VStack(alignment: .leading, spacing: Space.section) {
          intro(say: say, subtitle: subtitle)
          content()
        }
        .padding(.horizontal, Space.gutter)
        .padding(.top, Space.l)
        .padding(.bottom, Space.section)
      }
      .ourioScrollEdges()
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)
    }

    /// A form whose `content` never scrolls: it sits whole on the actions, and the title above it scrolls in what
    /// room is left. Under the keyboard on an SE a scrolling form would leave the code field or its buttons under
    /// Join, and the field keeps its identity (and its focus) as the room changes.
    func pinnedForm<Content: View>(
      say: String? = nil, subtitle: String?, @ViewBuilder content: () -> Content
    ) -> some View {
      VStack(alignment: .leading, spacing: Space.section) {
        ViewThatFits(in: .vertical) {
          intro(say: say, subtitle: subtitle)
            .padding(.horizontal, Space.gutter)
            .padding(.top, Space.l)
          ScrollView {
            intro(say: say, subtitle: subtitle)
              .padding(.horizontal, Space.gutter)
              .padding(.top, Space.l)
          }
          .ourioScrollEdges()
          .scrollIndicators(.hidden)
          .scrollBounceBehavior(.basedOnSize)
          .scrollDismissesKeyboard(.interactively)
        }
        .layoutPriority(1)
        content()
          .padding(.horizontal, Space.gutter)
        Spacer(minLength: 0)
      }
    }

    private func intro(say: String?, subtitle: String?) -> some View {
      VStack(alignment: .leading, spacing: Space.m) {
        PageTitle(title)
        if let say { MochiSays(text: LocalizedStringKey(say), avatar: flow.coat.avatar) }
        if let subtitle {
          Text(subtitle)
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    func optionRow(
      _ option: OnboardingOption, multi: Bool, picked: Bool,
      action: @escaping () -> Void
    ) -> some View {
      Button(action: action) {
        HStack(spacing: Space.m) {
          if let emoji = option.emoji { Text(emoji) }
          Text(option.label.text(for: language))
            .font(.ourioBody)
            .foregroundStyle(Ink.text)
          Spacer(minLength: 0)
          if multi {
            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
              .foregroundStyle(picked ? Ink.accentText : Ink.textTertiary)
              .font(.title3)
          } else if picked {
            Image(systemName: "checkmark")
              .foregroundStyle(Ink.accentText)
              .fontWeight(.semibold)
          }
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .rowCell()
      .accessibilityAddTraits(picked ? .isSelected : [])
    }

    static func progressRow(_ title: LocalizedStringKey) -> some View {
      HStack {
        Text(title)
          .font(.ourioBody)
          .foregroundStyle(Ink.text)
        Spacer()
        ProgressView().tint(Ink.accentText)
      }
      .rowCell()
    }

    func progressRow(_ title: LocalizedStringKey) -> some View { Self.progressRow(title) }

    /// Pinned under every page, the primary always last, `Space.s` above the safe area, so it sits in the same place
    /// on every page; a page's quiet secondary stacks above it and pushes nothing below.
    @ViewBuilder var actions: some View {
      if flow.page != .stopped {
        ActionSlot {
          primaryAction
            .accessibilityIdentifier("onboarding.primary")
        } secondary: {
          secondaryAction
        }
        .modifier(WelcomeActionsReveal(start: flow.page == .welcome ? welcomeStart : nil))
      }
    }

    @ViewBuilder private var primaryAction: some View {
      if flow.page == .invite, case .waiting(let code, _, _)? = pairing?.onboardingState,
        !flow.invited
      {
        Button {
          flow.invited = true
          tapTick += 1
          shareInvite(code)
        } label: {
          Text("Share invite").frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle())
      } else {
        Button(action: primaryTapped) {
          Text(primaryTitle).frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canContinue)
      }
    }

    private func shareInvite(_ code: String) {
      InviteShareSheet.present(inviteMessage(code)) { flow.inviteShared($0) }
    }

    @ViewBuilder private var secondaryAction: some View {
      switch flow.page {
      case .welcome where pairing != nil:
        Button(
          linkCopied
            ? LocalizedStringKey("Join with the copied invite") : "I have an invite code"
        ) {
          tapTick += 1
          if linkCopied { flow.copiedInviteUsed() }
          flow.join()
        }
        .buttonStyle(SecondaryButtonStyle())
      case .invite:
        if case .waiting(let code, _, _)? = pairing?.onboardingState, flow.invited {
          Button {
            shareInvite(code)
          } label: {
            Text("Share again").frame(maxWidth: .infinity)
          }
          .buttonStyle(QuietButtonStyle())
        } else if !flow.invited {
          Button("I'll invite them later") {
            tapTick += 1
            flow.continueTapped()
          }
          .buttonStyle(QuietButtonStyle())
        }
      case .welcome, .join, .question, .stopped, .togetherSince, .catCoat, .catName, .notifications,
        .widget:
        EmptyView()
      }
    }

    private func primaryTapped() {
      tapTick += 1
      if flow.page == .join, let pairing {
        pairing.submit(code: flow.joinCode)
      } else if flow.page == .invite, !flow.invited, let pairing {
        pairing.createInvite()
      } else {
        flow.continueTapped()
      }
    }

    private var primaryTitle: LocalizedStringKey {
      switch flow.page {
      case .welcome: "Let's go"
      case .join: isClaiming ? "Joining…" : "Join"
      case .invite: flow.invited ? "Continue" : failedInvite ? "Try again" : "Get my code"
      case .notifications: "Turn on notifications"
      case .widget: "Got it"
      default: "Continue"
      }
    }

    private var canContinue: Bool {
      switch flow.page {
      case .question: flow.answer != nil
      case .join:
        signedIn && !isClaiming
          && [InviteCode.length, InviteCode.reviewLength].contains(flow.joinCode.count)
      case .invite: flow.invited || isChoosing
      default: true
      }
    }

    private var isChoosing: Bool {
      if case .choosing? = pairing?.onboardingState { signedIn } else { false }
    }

    private var failedInvite: Bool {
      OnboardingFlow.failure(in: pairing?.onboardingState, on: .invite) != nil
    }

    private var isClaiming: Bool {
      if case .claiming = pairing?.onboardingState { true } else { false }
    }

    func rangeBinding(_ range: OnboardingRangeStep) -> Binding<Int> {
      Binding {
        flow.values[range.id] ?? OnboardingFlow.initialValue(range)
      } set: {
        flow.values[range.id] = $0
      }
    }

    func textBinding(_ field: OnboardingTextStep) -> Binding<String> {
      Binding {
        flow.texts[field.id] ?? ""
      } set: {
        flow.texts[field.id] = String($0.prefix(field.maxLength))
      }
    }
  }

  /// The welcome's actions come in on the script's last beat; every other page shows them at once.
  private struct WelcomeActionsReveal: ViewModifier {
    let start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
      if let start, !reduceMotion {
        TimelineView(.animation) { context in
          let progress = WelcomeScript.standard.progress(
            .actions, at: context.date.timeIntervalSince(start))
          content.opacity(progress).offset(y: 10 * (1 - progress))
        }
      } else {
        content
      }
    }
  }

  /// The invite waits for the account. An answer usually comes in a few seconds; past
  /// `patience` a calm line and a retry show, and a retry waits that long again before showing
  /// them. The retry signs in with the same account key, so it never makes a second account.
  struct ConnectingRow: View {
    /// The sign-in stopped on it: said at once, with no spinner, since it waits for a retry.
    let failure: SignInFailure?
    let retry: (() -> Void)?
    @State private var attempt = 0
    @State private var waitedLong = false

    static let patience: Duration = .seconds(8)

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        if let failure {
          ErrorLine(failure.connectingMessage)
          if let retry {
            RetryButton {
              attempt += 1
              retry()
            }
            .accessibilityIdentifier("onboarding.retryConnecting")
          }
        } else {
          GroupedSection { OnboardingView.progressRow("Connecting…") }
        }
        if failure == nil, waitedLong, let retry {
          VStack(alignment: .leading, spacing: Space.s) {
            Text("This is taking longer than usual. Check your connection, or try again.")
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
            RetryButton {
              attempt += 1
              retry()
            }
            .accessibilityIdentifier("onboarding.retryConnecting")
          }
          .transition(.opacity)
        }
      }
      .animation(Motion.fade(), value: waitedLong)
      .animation(Motion.fade(), value: failure)
      .task(id: attempt) {
        waitedLong = false
        do {
          try await Task.sleep(for: Self.patience)
          waitedLong = true
        } catch {}
      }
    }
  }
#endif
