import Design
import ProfileInterface
import RoomInterface
import SwiftUI
import UsInterface
import WidgetUI
import Wire

#if canImport(UIKit)

  /// Server questions are drawn by their kind, so a new question needs no app update.
  public struct OnboardingView: View {
    @Bindable var flow: OnboardingFlow
    /// The invite comes from the pairing on the server; nil in a build without one.
    let pairing: (any OnboardingPairing)?
    let scenery: any OnboardingScenery
    /// The invite needs the account; until the sign-in finishes the page waits for it.
    var signedIn: Bool
    /// Where invite links point: the server, which hands `/i/<code>` to the app.
    var inviteBase: URL?
    /// The account already has a partner, as when the pairing finished while the app was closed.
    var alreadyPaired: Bool
    /// The pairing finished, on either side.
    var paired: () -> Void
    /// Dev server only: pairs with a bot partner instead of waiting for a real one; nil elsewhere.
    var demoPartner: (() -> Void)?
    /// Starts the account's sign-in again, with the same account key, when it seems stuck.
    var retrySignIn: (() -> Void)?
    /// Why the sign-in stopped; nil while it runs or once it is done.
    var signInFailure: SignInFailure?

    public init(
      flow: OnboardingFlow, pairing: (any OnboardingPairing)?, scenery: any OnboardingScenery,
      signedIn: Bool = false,
      inviteBase: URL? = nil, alreadyPaired: Bool = false, paired: @escaping () -> Void = {},
      demoPartner: (() -> Void)? = nil, retrySignIn: (() -> Void)? = nil,
      signInFailure: SignInFailure? = nil
    ) {
      self.signInFailure = signInFailure
      self.flow = flow
      self.pairing = pairing
      self.scenery = scenery
      self.signedIn = signedIn
      self.inviteBase = inviteBase
      self.alreadyPaired = alreadyPaired
      self.paired = paired
      self.demoPartner = demoPartner
      self.retrySignIn = retrySignIn
    }

    let language = Locale.current.language.languageCode?.identifier

    @State private var scanning = false
    @State private var pasteMissed = false
    @State private var typedLookalike = false
    @State private var typedCode = ""
    @State private var errorTick = 0
    @State var tapTick = 0
    @State private var wavedTick = 0
    @State var welcomeStart = Date()
    /// A link is on the clipboard, as the invite page's App Store button leaves it; the welcome offers to join.
    @State var linkCopied = false
    @Environment(\.scenePhase) private var scenePhase
    /// Only with `-uitestWelcomeProbe`: counts the welcome timeline's late frames. The UI test adds
    /// `-uitestWelcomeProbeHarness` and signals when its launch handling is done.
    @State private var probe: HitchProbe? =
      ProcessInfo.processInfo.arguments.contains("-uitestWelcomeProbe")
      ? HitchProbe(
        waitsForHarness: ProcessInfo.processInfo.arguments.contains("-uitestWelcomeProbeHarness"))
      : nil

    /// One persistent background and header; only the page between the header and the actions changes.
    public var body: some View {
      ZStack {
        scenery.heroBackdrop()
        if flow.page == .welcome { scenery.warmBackdrop().transition(.opacity) }
        VStack(spacing: 0) {
          header
          page
            .id(flow.index)
            .transition(
              .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
                .combined(with: .opacity)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
          actions
        }
      }
      .tint(Ink.accentText)
      .animation(.smooth(duration: 0.35), value: flow.index)
      .haptic(.selection, trigger: flow.picks)
      .haptic(.selection, trigger: flow.coat)
      .haptic(.selection, trigger: flow.index)
      .haptic(.confirm, trigger: tapTick)
      .haptic(.confirm, trigger: wavedTick)
      .haptic(.success, trigger: isPaired)
      .haptic(.wrong, trigger: errorTick)
      .overlay(alignment: .topLeading) { probeLabel }
      .task { await flow.load() }
      // Asks only whether a link is there, which shows no paste prompt; the code page reads it.
      .task(id: [flow.page == .welcome, scenePhase == .active]) {
        guard flow.page == .welcome, scenePhase == .active else { return }
        linkCopied = await Self.clipboardHasLink()
      }
      .onChange(of: flow.index, initial: true) { flow.appeared() }
      // A failure belongs to the step it happened on: leaving the step clears it.
      .onChange(of: flow.index) { clearFailure() }
      .onChange(of: pairing?.onboardingState) { _, state in
        if OnboardingFlow.failure(in: state, on: flow.page) != nil { errorTick += 1 }
      }
      .task(id: [flow.page == .invite, signedIn]) {
        guard flow.page == .invite, signedIn, let pairing,
          case .choosing(nil, _) = pairing.onboardingState
        else { return }
        pairing.createInvite()
      }
      .onChange(of: isPaired || alreadyPaired, initial: true) { _, joined in
        guard joined else { return }
        flow.partnerJoined()
        if isPaired { paired() }
      }
      .sheet(isPresented: $scanning) { scanner }
    }

    @ViewBuilder private var probeLabel: some View {
      if let summary = probe?.summary {
        Text(summary)
          .font(.ourioMicro)
          .foregroundStyle(.clear)
          .accessibilityIdentifier("welcome.probe")
          .accessibilityLabel(summary)
      }
    }

    func clearFailure() {
      if case .choosing(.some, _)? = pairing?.onboardingState { pairing?.cancel() }
    }

    private var isPaired: Bool {
      if case .paired = pairing?.onboardingState { true } else { false }
    }

    var title: String {
      switch flow.page {
      case .welcome: ""
      case .join: String(localized: "Enter your invite code")
      case .question(let step): step.title.text(for: language)
      case .stopped: String(localized: "See you in a few years")
      case .togetherSince: String(localized: "When did your story start?")
      case .catCoat: String(localized: "Choose your cat")
      case .catName: String(localized: "Name your cat")
      case .invite: String(localized: "Invite your partner")
      case .notifications: String(localized: "Don't miss a drawing")
      case .widget: String(localized: "Keep \(flow.cat) on your Home Screen")
      }
    }

    /// Back, progress and Skip, in a row of a fixed height so the pages never move under it. The welcome and the
    /// stop screen keep the row, empty.
    private var header: some View {
      HStack {
        if showsHeader {
          Button {
            flow.back()
          } label: {
            Image(systemName: "chevron.left")
              .font(.body.weight(.semibold))
              .frame(width: Size.control, height: Size.control)
              .contentShape(.rect)
          }
          .accessibilityLabel("Back")
          ProgressView(value: flow.progress)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Step \(flow.index) of \(flow.pages.count - 1)")
          if flow.canSkip {
            Button("Skip") { flow.skip() }
              .font(.ourioBody)
              .frame(minWidth: Size.control, minHeight: Size.control)
          } else {
            Color.clear.frame(width: Size.control, height: Size.control)
          }
        }
      }
      .padding(.horizontal, Space.s)
      .frame(height: Size.control + Space.s)
      // Chrome in a row of a fixed height: capped as the app's header is.
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var showsHeader: Bool { flow.page != .welcome && flow.page != .stopped }

    // MARK: Pages

    @ViewBuilder private var page: some View {
      switch flow.page {
      case .welcome: welcome
      case .join: join
      case .question(let step): question(step)
      case .stopped: stopped
      case .togetherSince: togetherSince
      case .catCoat: catCoat
      case .catName: catName
      case .invite: invite
      case .notifications: notifications
      case .widget: widget
      }
    }

    private var welcome: some View {
      WelcomeView(
        start: welcomeStart, scenery: scenery, coat: flow.coat, waved: { wavedTick += 1 },
        probe: probe
      )
      .onAppear { probe?.restart = { welcomeStart = .now } }
    }

    @ViewBuilder private func question(_ step: OnboardingStep) -> some View {
      switch step {
      case .single(let choice), .multi(let choice):
        form(subtitle: choice.subtitle?.text(for: language)) {
          GroupedSection(inset: Space.l) {
            ForEach(choice.options, id: \.id) { option in
              optionRow(
                option, multi: step.isMulti,
                picked: flow.picks[choice.id]?.contains(option.id) ?? false
              ) {
                flow.toggle(option, in: step)
              }
            }
          }
        }
      case .range(let range):
        form(subtitle: range.subtitle?.text(for: language)) {
          GroupedSection(inset: Space.l) {
            Picker(range.title.text(for: language), selection: rangeBinding(range)) {
              ForEach(
                Array(stride(from: range.min, through: range.max, by: range.step)), id: \.self
              ) { value in
                Text(range.unit.map { "\(value) \($0.text(for: language))" } ?? "\(value)").tag(
                  value)
              }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .rowCell()
          }
        }
      case .text(let field):
        form(subtitle: field.subtitle?.text(for: language)) {
          Field(field.placeholder?.text(for: language) ?? "", text: textBinding(field))
            .submitLabel(.done)
        }
      }
    }

    private var catCoat: some View {
      // The cat takes the height the title, her name and the chips leave; when they leave too little (large text),
      // the page scrolls with a smaller cat.
      ViewThatFits(in: .vertical) {
        coatPage(stage: nil)
        ScrollView { coatPage(stage: 200) }.ourioScrollEdges()
          .scrollBounceBehavior(.basedOnSize)
      }
    }

    private func coatPage(stage: CGFloat?) -> some View {
      VStack(alignment: .leading, spacing: Space.l) {
        PageTitle(title)
          .padding(.horizontal, Space.gutter)
        CoatPicker(coat: $flow.coat, stageHeight: stage)
      }
      .padding(.top, Space.l)
      .padding(.bottom, Space.s)
    }

    private static let nameIdeas = ["Mochi", "Tofu", "Biscuit", "Pumpkin", "Luna", "Miso"]

    private var catName: some View {
      form(
        say: "What should we call me?",
        subtitle: String(localized: "You can change it later. Skip and I stay Mochi.")
      ) {
        Field(CatProfile.defaultName, text: $flow.catName, font: .ourioHeadline)
          .submitLabel(.done)
          .onChange(of: flow.catName) { _, new in
            if new.count > CatProfile.nameLimit {
              flow.catName = String(new.prefix(CatProfile.nameLimit))
            }
          }
        VStack(alignment: .leading, spacing: Space.s) {
          SectionHeader(String(localized: "Pronouns"))
          PronounPicker(selection: flow.catPronouns) { flow.catPronouns = $0 }
        }
        GroupedSection(header: String(localized: "Ideas"), inset: Space.l) {
          ForEach(Self.nameIdeas, id: \.self) { idea in
            optionRow(
              OnboardingOption(
                id: OnboardingOptionId(idea), label: LocalizedText(en: idea, ru: idea)),
              multi: false, picked: flow.catName == idea
            ) { flow.catName = idea }
          }
        }
      }
      .haptic(trigger: flow.catName) { _, new in Self.nameIdeas.contains(new) ? .selection : nil }
    }

    private var invite: some View {
      form(
        say: "I'm happier with two of you!",
        subtitle: String(
          localized: "Send them your code. They type it in Ourio to join you and \(flow.cat).")
      ) {
        if let pairing {
          switch pairing.onboardingState {
          case .waiting(let code, let expiresAt, _):
            inviteCard(pairing, code: code, expiresAt: expiresAt)
          case .choosing(nil, _) where !signedIn:
            ConnectingRow(failure: signInFailure, retry: retrySignIn)
          case .creating, .claiming:
            GroupedSection { progressRow("Getting your code…") }
          case .choosing:
            if let failure = OnboardingFlow.failure(in: pairing.onboardingState, on: .invite) {
              ErrorLine(failure.message)
            }
          case .paired:
            GroupedSection {
              Row(
                String(localized: "You're paired!"), symbol: "heart.fill", tint: UsTint.blush.color)
            }
          }
        }
        if let demoPartner, !isPaired, !alreadyPaired {
          SecondaryButton(
            String(localized: "Try with a demo partner"), symbol: "person.fill.questionmark",
            action: demoPartner)
        }
      }
    }

    /// The code and its QR as one card, everything on the page's leading edge: the code to read out, when it runs out,
    /// and the QR beside a line that says what it is for.
    private func inviteCard(_ pairing: any OnboardingPairing, code: String, expiresAt: Int)
      -> some View
    {
      Card {
        VStack(alignment: .leading, spacing: Space.m) {
          VStack(alignment: .leading, spacing: Space.xs) {
            Text("Your code")
              .font(.ourioCaption.weight(.semibold))
              .foregroundStyle(Ink.textSecondary)
            Text(pairing.spaced(code))
              .font(.system(.largeTitle, design: .monospaced, weight: .bold))
              .foregroundStyle(Ink.text)
              .minimumScaleFactor(0.5)
              .lineLimit(1)
              .accessibilityLabel("Your code: \(code)")
            TimelineView(.periodic(from: .now, by: 1)) { context in
              Text(pairing.expiry(expiresAt: expiresAt, now: context.date))
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
                .monospacedDigit()
            }
          }
          if let image = QRCode.image(for: inviteLink(code)) {
            Rectangle().fill(Ink.separator).frame(height: 0.5)
            HStack(alignment: .center, spacing: Space.l) {
              Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: Self.qrSide, height: Self.qrSide)
                .padding(Space.s)
                .cornerFill(.inner, .white)
                .accessibilityLabel("QR code of your invite")
              Text("Next to you? They can scan this with their camera.")
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
          }
        }
      }
    }

    /// Big enough for a phone camera at arm's length, small enough to leave the line beside it room on an SE.
    private static let qrSide: CGFloat = 120

    private var join: some View {
      let failure = OnboardingFlow.failure(in: pairing?.onboardingState, on: .join)
      return pinnedForm(
        say: "Who's waiting for me?",
        subtitle: String(localized: "It's in the message your partner sent, or on their screen.")
      ) {
        VStack(alignment: .leading, spacing: Space.section) {
          VStack(alignment: .leading, spacing: Space.s) {
            codeField(failed: failure != nil)
            codeStatus(failure)
              // Wraps rather than cut off when the keyboard leaves the form little height.
              .fixedSize(horizontal: false, vertical: true)
          }
          HStack(spacing: Space.m) {
            PasteCapsuleButton(String.self) { texts in
              Task { @MainActor in pasted(texts.first ?? "") }
            }
            if InviteScanner.isAvailable {
              Button {
                scanning = true
              } label: {
                Label("Scan", systemImage: "qrcode.viewfinder")
              }
              .buttonStyle(SecondaryButtonStyle())
            }
          }
        }
      }
      // Only after "Join with the copied invite": iOS asks before an app reads the clipboard, and that question
      // belongs to a tap that asked for the copied invite, not to opening the page.
      .task { if flow.joinCode.isEmpty, linkCopied { pasteCode() } }
    }

    private func codeField(failed: Bool) -> some View {
      Field(
        "K7QM4 R2XHP",
        text: $typedCode,
        font: .system(.title2, design: .monospaced, weight: .bold), failed: failed
      )
      // A focused field doesn't redraw from a binding that rewrites what was typed, so the field keeps its own
      // text and is set back to the grouped code after each edit.
      .onChange(of: typedCode) { _, typed in
        guard typed != InviteCode.grouped(flow.joinCode) else { return }
        let entry = InviteInput.Entry(typed)
        flow.joinCode = entry.code
        pasteMissed = entry.isMessageWithoutCode
        typedLookalike = entry.droppedLookalike
        clearFailure()
        typedCode = InviteCode.grouped(entry.code)
      }
      .onChange(of: flow.joinCode, initial: true) { _, code in
        if typedCode != InviteCode.grouped(code) { typedCode = InviteCode.grouped(code) }
      }
      .textInputAutocapitalization(.characters)
      .autocorrectionDisabled()
      // Latin letters and digits whatever keyboard the phone has open.
      .keyboardType(.asciiCapable)
      .textContentType(.oneTimeCode)
      .accessibilityLabel("Invite code")
      .accessibilityIdentifier("join.code")
    }

    /// One line under the field: what went wrong, or else what a code looks like. They never stack.
    @ViewBuilder private func codeStatus(_ failure: OnboardingPairingFailure?) -> some View {
      if let failure {
        ErrorLine(failure.message)
      } else if pasteMissed {
        ErrorLine(
          String(
            localized: "There's no code in what you copied. Copy your partner's message again."))
      } else if typedLookalike {
        ErrorLine(InviteInput.lookalikeHint)
      } else {
        Text(InviteInput.rule)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityIdentifier("join.rule")
      }
    }

    private var scanner: some View {
      InviteScanner { code in
        scanning = false
        flow.joinCode = code
        tapTick += 1
      }
      .ignoresSafeArea()
      .overlay(alignment: .topTrailing) {
        GlassIconButton(symbol: "xmark", label: "Close") { scanning = false }
          .padding(Space.gutter)
      }
    }

    /// Off the main actor: the pasteboard answers on a queue of its own, where a main-actor closure would trap.
    nonisolated private static func clipboardHasLink() async -> Bool {
      await withCheckedContinuation { done in
        UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { @Sendable result in
          done.resume(returning: (try? result.get())?.contains(.probableWebURL) ?? false)
        }
      }
    }

    /// Fills the field from the clipboard when it holds a code. Reading it is what asks iOS for the paste permission.
    private func pasteCode() {
      guard UIPasteboard.general.hasStrings, let text = UIPasteboard.general.string else { return }
      let code = InviteInput.pasted(text)
      guard InviteCode.parsed(code) != nil else { return }
      flow.joinCode = code
      clearFailure()
    }

    private func pasted(_ text: String) {
      let code = InviteInput.pasted(text)
      pasteMissed = code.isEmpty
      typedLookalike = false
      guard !code.isEmpty else { return }
      flow.joinCode = code
      clearFailure()
      tapTick += 1
    }

    private func inviteLink(_ code: String) -> String {
      inviteBase.map { InviteCode(code).link(on: $0).absoluteString } ?? code
    }

    private var stopped: some View {
      form(
        subtitle: String(
          localized: "Ourio is for 13 and up. Your cat will be waiting when you're older.")
      ) {
        EmptyView()
      }
    }

    private var togetherSince: some View {
      form(
        say: "I'll count your days together!",
        subtitle: String(
          localized: "Your partner sees the same day. You can change it in your profile.")
      ) {
        GroupedSection {
          DatePicker(
            "Together since", selection: $flow.togetherSince, in: ...Date.now,
            displayedComponents: .date
          )
          .datePickerStyle(.wheel)
          .labelsHidden()
          .frame(maxWidth: .infinity)
          .padding(.vertical, Space.s)
        }
      }
    }

    private var notifications: some View {
      form(
        say: "I'll tell you when they think of you.",
        subtitle: String(localized: "Only for your partner and \(flow.cat). Never ads.")
      ) {
        GroupedSection {
          Row(
            String(localized: "Your partner drew you something"), symbol: "scribble.variable",
            tint: UsTint.lilac.color)
          Row(
            String(localized: "\(flow.cat) is hungry"), symbol: "fork.knife",
            tint: UsTint.honey.color)
          Row(
            String(localized: "Your day together is tomorrow"), symbol: "heart.fill",
            tint: UsTint.blush.color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Examples of notifications")
      }
    }

    private var widget: some View {
      form(subtitle: String(localized: "Notes and \(flow.cat), without opening the app.")) {
        GroupedSection {
          Row(
            String(localized: "Touch and hold the Home Screen"), symbol: "1.circle.fill",
            tint: UsTint.honey.color)
          Row(
            String(localized: "Tap Edit, then Add Widget"), symbol: "2.circle.fill",
            tint: UsTint.honey.color)
          Row(
            String(localized: "Find Ourio and pick a size"), symbol: "3.circle.fill",
            tint: UsTint.honey.color)
        }
      }
    }

    func inviteMessage(_ code: String) -> String {
      guard let link = inviteBase.map(InviteCode(code).link(on:)) else {
        return String(localized: "Join me in Ourio! Open the app and enter my code: \(code)")
      }
      return String(localized: "Join me in Ourio! \(link.absoluteString) or enter my code: \(code)")
    }
  }

  struct PageTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
      Text(text)
        .font(.ourioLargeTitle)
        .foregroundStyle(Ink.text)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
    }
  }

  private struct Portrait: View {
    let name: String
    let size: CGFloat

    var body: some View {
      Group {
        if let image = UIImage(named: name) {
          Image(uiImage: image).resizable().scaledToFill()
        } else {
          Image(systemName: "cat.fill").font(.system(size: size * 0.45)).foregroundStyle(
            Ink.heroInk)
        }
      }
      .frame(width: size, height: size)
      .background(
        RadialGradient(
          colors: [Color(hex: 0xFFF4E4), Color(hex: 0xF2C08A)], center: .init(x: 0.5, y: 0.35),
          startRadius: 0, endRadius: size * 0.75)
      )
      .clipShape(.circle)
      .accessibilityHidden(true)
    }
  }

  struct MochiSays: View {
    let text: LocalizedStringKey
    let avatar: String
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let avatarSide: CGFloat = 52

    init(text: LocalizedStringKey, avatar: String) {
      self.text = text
      self.avatar = avatar
    }

    var body: some View {
      // At accessibility sizes the bubble goes under her face, so its words keep the full width.
      let layout =
        typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
        : AnyLayout(HStackLayout(alignment: .center, spacing: Space.s))
      layout {
        Portrait(name: avatar, size: Self.avatarSide)
        SpeechBubble(
          tail: typeSize.isAccessibilitySize ? .top(x: Self.avatarSide / 2) : .leading
        ) {
          Text(text)
            .font(.ourioCallout.weight(.semibold))
            .foregroundStyle(Ink.text)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  extension OnboardingStep {
    fileprivate var isMulti: Bool { if case .multi = self { true } else { false } }

    fileprivate var title: LocalizedText {
      switch self {
      case .single(let step), .multi(let step): step.title
      case .range(let step): step.title
      case .text(let step): step.title
      }
    }
  }
#endif
