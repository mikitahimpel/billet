#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import PhotosUI
  import ProfileInterface
  import SwiftUI
  import Design
  import UsInterface

  public struct DatesScreen: View {
    let state: any UsHost

    public init(state: any UsHost) {
      self.state = state
    }

    private enum Mode: String, CaseIterable {
      case swipe = "Swipe"
      case dates = "Our dates"
      case surprise = "Surprise us"
    }

    @State private var mode: Mode = .swipe
    @State private var filter = DateFilter()

    @State private var matched: DateIdea?
    @State private var planner: PlannerTarget?
    @State private var finishing: PlannedDate?
    /// The idea just liked without a match yet, for a short line under the deck.
    @State private var likedAlone: Int?

    @State private var surpriseIdea: DateIdea?
    @State private var shown: Set<Int> = []
    @State private var rerolls = 0
    @State private var rolling = false
    @State private var didRoll = false
    /// The scroll view's height inside its bars and the content's padding: what the swipe page fills.
    @State private var freeHeight: CGFloat = 0
    /// The swipe page's height without its card: the line over the deck, the stack's edge, the buttons.
    @State private var swipeChrome: CGFloat = 0

    private var us: UsStore { state.us }

    public var body: some View {
      BilletSheet("Date night", scrolls: false) {
        ScrollView {
          VStack(alignment: .leading, spacing: Space.l) {
            switch mode {
            case .swipe: swipeContent
            case .dates: datesContent
            case .surprise:
              surpriseContent
                .haptic(trigger: surpriseIdea?.id) { _, new in new == nil ? nil : .success }
            }
          }
          .padding(.horizontal, Space.gutter)
          .padding(.top, Self.contentTop)
          .padding(.bottom, Self.contentBottom)
          .background(alignment: .top) { viewportProbe }
        }
        .scrollIndicators(.hidden)
        .sheetHeader {
          SheetSubtitle(text: "Swipe together, or let \(CatProfile.name()) pick")
          controls
        }
        .overlay { matchOverlay }
      } primary: {
        primaryAction
      } secondary: {
        secondaryAction
      }
      .sheet(item: $planner) { target in
        DatePlannerSheet(state: state, target: target) { mode = .dates }
      }
      .sheet(item: $finishing) { plan in
        DateDoneSheet(state: state, plan: plan)
      }
    }

    /// Swipe counts what's left in this partner's deck, Surprise everything in season.
    private func fitting(_ filter: DateFilter) -> Int {
      switch mode {
      case .swipe: us.deck(for: state.viewer, filter: filter).count
      case .surprise, .dates:
        DateIdea.all.filter { filter.allows($0) && $0.inSeason(.current) }.count
      }
    }

    // MARK: Swipe

    private var swipeContent: some View {
      let deck = us.deck(for: state.viewer, filter: filter)
      let partner = state.profile.partnerWords.subject
      return VStack(alignment: .leading, spacing: Space.l) {
        HStack(spacing: Space.s) {
          Monogram(partner: state.viewer, profile: state.profile, size: 22)
          Text(
            likedAlone != nil
              ? "Saved. If \(partner) loves it too, it's a match"
              : us.swipes[state.viewer, default: [:]].isEmpty
                ? "Swipe right on an idea you'd love, left to pass"
                : deck.first.map { us.isSecondLook($0.id, for: state.viewer) } == true
                  ? "Another look at the ones you skipped"
                  : "Your turn, then \(partner)"
          )
          .font(.ourioCaption.weight(.semibold))
          .foregroundStyle(Ink.textSecondary)
          .contentTransition(.opacity)
        }
        .task(id: likedAlone) {
          guard likedAlone != nil else { return }
          try? await Task.sleep(for: .seconds(2.5))
          withAnimation(.easeOut(duration: 0.3)) { likedAlone = nil }
        }

        if deck.isEmpty {
          deckEnd
        } else {
          SwipeDeck(deck: deck, cardHeight: swipeCardHeight, onSwipe: commitSwipe)
        }
      }
      .onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: { height in
        guard !deck.isEmpty else { return }
        swipeChrome = max(0, height - swipeCardHeight)
      }
    }

    /// As tall as the scroll view's visible part, from the first frame: `onScrollGeometryChange` reports
    /// only once the geometry changes, which a sheet shown fresh may never do.
    private var viewportProbe: some View {
      Color.clear
        .containerRelativeFrame(.vertical)
        .onGeometryChange(for: CGFloat.self) {
          $0.size.height
        } action: { height in
          freeHeight = max(0, height - Self.contentTop - Self.contentBottom)
        }
        .accessibilityHidden(true)
    }

    private static let contentTop = Space.s
    /// Room under the buttons, so they rest clear of the home indicator.
    private static let contentBottom = Space.xl + Space.s

    /// What a card with a picture is given: the height the sheet has left, so the deck and its buttons
    /// fill the page; on a short screen or at a large text size `minimumCard`, and the page scrolls. A
    /// card of words alone ignores it and is as tall as its words.
    private var swipeCardHeight: CGFloat {
      guard freeHeight > 0, swipeChrome > 0 else { return Self.minimumCard }
      return max(Self.minimumCard, freeHeight - swipeChrome)
    }

    private static let minimumCard: CGFloat = 420

    /// What to do once this partner has liked every card that fits; skipped ones come back in the deck.
    private var deckEnd: some View {
      let toPlan = us.matches.count
      let partner = state.profile.partnerWords.sentenceStart
      let partnerLeft = us.unseenCount(for: state.otherPartner, filter: filter)
      let text =
        if partnerLeft > 0 {
          "\(partner) has \(partnerLeft) left to swipe. New matches land in Our dates."
        } else if filter.isEmpty {
          "You've liked every idea. Plan your matches or surprise each other."
        } else {
          "Loosen a filter for more."
        }
      return EmptyState(
        icon: .init(symbol: "rectangle.stack.fill", tint: .sage), title: "That's the whole deck",
        text: text
      ) {
        VStack(spacing: Space.m) {
          if toPlan > 0 {
            PrimaryButton(toPlan == 1 ? "Plan your match" : "Plan one of \(toPlan) matches") {
              withAnimation(Motion.spring(0.25)) { mode = .dates }
            }
          }
          SecondaryButton("Surprise us") {
            withAnimation(Motion.spring(0.25)) { mode = .surprise }
          }
          if !filter.isEmpty {
            SecondaryButton("Clear filters") {
              withAnimation(Motion.spring(0.2)) { filter = DateFilter() }
            }
          }
        }
      }
    }

    private func matchesRow(_ matches: [DateIdea]) -> some View {
      VStack(alignment: .leading, spacing: Space.s) {
        sectionTitle("To plan", caption: "You both loved these")
        ScrollView(.horizontal) {
          HStack(alignment: .top, spacing: Space.item) {
            ForEach(matches) { idea in
              Button {
                planner = PlannerTarget(ideaID: idea.id)
              } label: {
                MatchTile(idea: idea)
              }
              .buttonStyle(PressScaleStyle())
            }
          }
        }
        .scrollIndicators(.hidden)
      }
    }

    private func commitSwipe(_ idea: DateIdea, liked: Bool) {
      // SwipeDeck calls this inside its own hand-off animation.
      let wasMatch = us.isMatch(idea.id)
      us.swipe(idea.id, liked: liked, by: state.viewer)
      state.streak.record()
      guard liked else { return }
      if !wasMatch, us.isMatch(idea.id) {
        matched = idea
      } else {
        likedAlone = idea.id
      }
    }

    @ViewBuilder
    private var matchOverlay: some View {
      if let idea = matched {
        DateMatchOverlay(idea: idea) {
          matched = nil
          planner = PlannerTarget(ideaID: idea.id)
        } onKeep: {
          withAnimation(Motion.spring(0.25)) { matched = nil }
        }
      }
    }

    // MARK: Surprise

    @ViewBuilder
    private var surpriseContent: some View {
      if let idea = surpriseIdea {
        DateIdeaCard(idea: idea)
      } else {
        EmptyState(
          icon: .init(symbol: "dice.fill", tint: .blush), title: surpriseTitle, text: surpriseText
        )
        .frame(maxWidth: .infinity, minHeight: freeHeight)
      }
    }

    private var surpriseTitle: String {
      if rolling { return "\(CatProfile.name()) is digging…" }
      if didRoll { return "Nothing fits" }
      return "Let \(CatProfile.name()) pick"
    }

    private var surpriseText: String {
      if didRoll, !rolling { return "Loosen a filter and draw again." }
      return "One idea out of the hat, from the ones that fit your filters."
    }

    private func roll() {
      guard !rolling else { return }
      rolling = true
      withAnimation(Motion.spring(0.2)) { surpriseIdea = nil }
      Task { @MainActor in
        try? await Task.sleep(for: .seconds(0.8))
        let pick = us.randomIdea(filter: filter, excluding: shown)
        withAnimation(Motion.spring(0.3)) {
          surpriseIdea = pick
          if let pick { shown.insert(pick.id) }
          didRoll = true
          rolling = false
        }
      }
    }

    private func reroll() {
      guard surpriseIdea != nil, !rolling else { return }
      rerolls += 1
      roll()
    }

    // MARK: Our dates

    /// Matches to plan, then planned dates, then the ones done: the path every liked idea takes.
    @ViewBuilder
    private var datesContent: some View {
      let toPlan = us.matches
      let comingUp = us.comingUp
      let done = us.done
      if toPlan.isEmpty, comingUp.isEmpty, done.isEmpty {
        EmptyState(
          icon: .init(symbol: "heart.text.square.fill", tint: .blush), title: "No dates yet",
          text: "Swipe together. When you both love an idea, it lands here."
        )
        .frame(maxWidth: .infinity, minHeight: freeHeight)
      } else {
        VStack(alignment: .leading, spacing: Space.section) {
          if !toPlan.isEmpty { matchesRow(toPlan) }
          if !comingUp.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
              sectionTitle("Coming up")
              ForEach(comingUp) { planCard($0) }
            }
          }
          if !done.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
              sectionTitle("Done", caption: done.count == 1 ? "1 date" : "\(done.count) dates")
              ForEach(done) { planCard($0) }
            }
          }
        }
      }
    }

    private var hasNoDates: Bool {
      us.matches.isEmpty && us.comingUp.isEmpty && us.done.isEmpty
    }

    private func planCard(_ plan: PlannedDate) -> some View {
      DatePlanCard(
        plan: plan,
        idea: DateIdea.idea(plan.ideaID),
        viewer: state.viewer,
        profile: state.profile,
        moments: state.moments,
        onEdit: { planner = PlannerTarget(ideaID: plan.ideaID, existing: plan) },
        onDelete: {
          DateReminders.cancel(plan.id)
          withAnimation(Motion.spring(0.25)) { us.deletePlan(plan.id) }
        },
        onDone: { finishing = plan })
    }

    private func sectionTitle(_ title: String, caption: String? = nil) -> some View {
      HStack(alignment: .firstTextBaseline) {
        Text(title)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
        Spacer(minLength: 0)
        if let caption {
          Text(caption)
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
        }
      }
    }

    // MARK: Shared controls

    /// One row in every mode, so the header keeps its height: the mode leading, the filters trailing
    /// and disabled where they don't apply.
    private var controls: some View {
      HStack(spacing: Space.s) {
        PlaceSwitch(
          "Mode", places: Mode.allCases.map { ($0, title(of: $0)) }, selection: $mode,
          identifier: "datesMode", badge: mode != .dates && !us.matches.isEmpty)
        Spacer(minLength: 0)
        filtersMenu
      }
    }

    private func title(of item: Mode) -> String {
      let waiting = item == .dates ? us.matches.count : 0
      return waiting > 0 ? "\(item.rawValue) · \(waiting)" : item.rawValue
    }

    private var filtersMenu: some View {
      let fits = fitting(filter)
      return GlassMenuButton(
        filter.isEmpty ? "Filters" : "Filters · \(filter.tags.count)",
        symbol: "line.3.horizontal.decrease"
      ) {
        Text(fits == 1 ? "1 idea fits" : "\(fits) ideas fit")
        Section("Quick picks") {
          ForEach(DatePreset.all) { preset in
            Toggle(preset.title, isOn: presetBinding(preset))
          }
        }
        tagSection("Where", DateIdea.Place.allCases.map(DateFilter.Tag.place))
        tagSection("Budget", DateIdea.Cost.allCases.map(DateFilter.Tag.cost))
        tagSection("Time", DateIdea.Length.allCases.map(DateFilter.Tag.length))
        if !filter.isEmpty {
          Button("Clear filters", systemImage: "xmark.circle", role: .destructive) {
            filter = DateFilter()
          }
        }
      }
      .disabled(mode == .dates)
      .accessibilityIdentifier("datesFilters")
      .haptic(.selection, trigger: filter)
    }

    /// The menu stays open while tags are ticked, so several can be chosen in one go.
    private func tagSection(_ title: String, _ tags: [DateFilter.Tag]) -> some View {
      Section(title) {
        ForEach(tags, id: \.self) { tag in
          Toggle(isOn: tagBinding(tag)) {
            Label(tag.title, systemImage: tag.symbol)
          }
        }
      }
      .menuActionDismissBehavior(.disabled)
    }

    private func tagBinding(_ tag: DateFilter.Tag) -> Binding<Bool> {
      Binding {
        filter.contains(tag)
      } set: { _ in
        filter.toggle(tag)
      }
    }

    private func presetBinding(_ preset: DatePreset) -> Binding<Bool> {
      Binding {
        filter == preset.filter
      } set: { isOn in
        filter = isOn ? preset.filter : DateFilter()
      }
    }

    // MARK: Actions

    @ViewBuilder
    private var primaryAction: some View {
      switch mode {
      case .swipe:
        EmptyView()
      case .dates:
        if hasNoDates {
          PrimaryButton("Start swiping") { mode = .swipe }
        }
      case .surprise:
        if let idea = surpriseIdea {
          PrimaryButton("Plan it") { planner = PlannerTarget(ideaID: idea.id) }
        } else {
          PrimaryButton(didRoll ? "Draw again" : "Draw a date", symbol: "dice.fill", action: roll)
            .disabled(rolling)
        }
      }
    }

    @ViewBuilder
    private var secondaryAction: some View {
      if mode == .surprise, surpriseIdea != nil {
        SecondaryButton(
          rerolls >= 3 ? "\(CatProfile.name()) is getting grumpy" : "Another one", style: .quiet,
          action: reroll)
      }
    }
  }

  // MARK: - Pieces

  struct PlannerTarget: Identifiable, Hashable {
    let ideaID: Int
    var existing: PlannedDate?

    var id: String { existing.map(\.id.uuidString) ?? "new-\(ideaID)" }
  }
#endif
