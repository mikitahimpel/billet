#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Tier lists: the game going on and the past games, a theme to pick, ranking, guessing, the
  /// wait for the partner, and both lists side by side. `plusSheet` is the app's Plus sheet,
  /// opened only by a tap on "See Ourio Plus" or a Plus theme.
  public struct TiersSheet: View {
    let model: TiersModel
    let partner: String
    let plusSheet: () -> AnyView
    @State private var showsPlus = false
    @State private var confirmingDrop = false
    @Environment(\.dismiss) private var dismiss

    public init(model: TiersModel, partner: String?, plusSheet: @escaping () -> AnyView) {
      self.model = model
      self.partner = partner ?? TiersCopy.fallbackPartner
      self.plusSheet = plusSheet
    }

    public var body: some View {
      sheet
        .sheet(isPresented: $showsPlus, onDismiss: { model.send(.appeared) }, content: plusSheet)
    }

    /// A page with a main action keeps it pinned at the sheet's bottom, a quieter one above it.
    /// The board pages hold still: a scroll under them would take a card's drag for itself.
    @ViewBuilder private var sheet: some View {
      if let pinned {
        BilletSheet(
          pinned.barTitle, subtitle: pinned.barSubtitle, scrolls: pinned.scrolls
        ) {
          chromed
        } primary: {
          PrimaryButton(pinned.primary.title, action: pinned.primary.send)
            .disabled(!pinned.primary.isEnabled)
            .accessibilityIdentifier(pinned.primary.identifier)
        } secondary: {
          if let secondary = pinned.secondary {
            SecondaryButton(secondary.title, style: .quiet, action: secondary.send)
              .disabled(!secondary.isEnabled)
              .accessibilityIdentifier(secondary.identifier)
          }
        }
      } else {
        BilletSheet(TiersCopy.title) {
          chromed
        }
      }
    }

    /// The bar's back chevron and "More" menu over whatever page is up.
    private var chromed: some View {
      content
        .sheetBack(TiersCopy.backTitle, action: goesBack ? { model.send(.backTapped) } : nil)
        .sheetMenu(isVisible: droppable && !startsOverInPlace) {
          Button(TiersCopy.dropGame, role: .destructive) { confirmingDrop = true }
        }
        .destructiveConfirmation(
          startsOverInPlace ? TiersCopy.newListTitle : TiersCopy.dropTitle,
          message: TiersCopy.dropMessage,
          action: startsOverInPlace ? TiersCopy.newListAction : TiersCopy.dropGame,
          isPresented: $confirmingDrop
        ) {
          model.send(.dropTapped)
        }
    }

    /// The overview of a game this phone started and may drop offers "New tier list" under its
    /// main action, so the bar's menu doesn't offer the same thing again.
    private var startsOverInPlace: Bool {
      guard let shown, shown.screen == .overview else { return false }
      return TiersMachine.droppable(shown) != nil
    }

    private var shown: TiersShown? {
      switch model.state {
      case .shown(let shown), .sending(let shown): shown
      case .idle, .loading, .closed, .failed: nil
      }
    }

    private var pinned: PinnedActions? {
      guard let shown else { return nil }
      let sending: Bool
      switch model.state {
      case .sending: sending = true
      case .idle, .loading, .closed, .failed, .shown: sending = false
      }
      switch shown.screen {
      case .ranking(let game, let board):
        return .board(
          title: "\(game.theme.emoji) \(game.theme.title)",
          subtitle: TiersCopy.placed(board.placedCount, of: board.cards.count),
          primary: SheetAction(
            sending ? TiersCopy.saving : TiersCopy.done, "tiersRankDone",
            isEnabled: board.isComplete && !sending
          ) { model.send(.rankingDone) })
      case .together(_, let board, _):
        return .board(
          title: TiersCopy.togetherTitle,
          subtitle: TiersCopy.placed(board.placedCount, of: board.cards.count),
          primary: SheetAction(
            TiersCopy.saveTogether, "tiersTogetherSave", isEnabled: board.isComplete && !sending
          ) { model.send(.togetherSaveTapped) })
      case .guessing:
        return .page(
          primary: SheetAction(
            sending ? TiersCopy.saving : TiersCopy.done, "tiersGuessDone", isEnabled: !sending
          ) { model.send(.guessesDone) },
          secondary: SheetAction(TiersCopy.skipGuessing, "tiersGuessSkip", isEnabled: !sending) {
            model.send(.guessesSkipped)
          })
      case .waiting(let game):
        let change =
          game.state == .ranking
          ? SheetAction(TiersCopy.changeList, "tiersChangeList") { model.send(.changeListTapped) }
          : nil
        return .page(
          primary: SheetAction(TiersCopy.done, "tiersWaitingDone") { dismiss() },
          secondary: change)
      case .sideBySide:
        return .page(
          primary: SheetAction(TiersCopy.done, "tiersSideBySideDone") { dismiss() },
          secondary: afterSideBySide(shown.home))
      case .overview:
        return overviewActions(shown.home)
      case .themes, .templates, .makeTheme:
        return nil
      }
    }

    /// The game going on is the overview's one thing to do: rank it, or see my list while the
    /// partner ranks. A game this phone started can make way for a new one, after a confirmation.
    private func overviewActions(_ home: TiersHome) -> PinnedActions? {
      guard let game = home.current else { return nil }
      let ranks = game.mine == nil
      let primary =
        ranks
        ? SheetAction(TiersCopy.rank, "tiersRank") { model.send(.rankTapped) }
        : SheetAction(TiersCopy.seeMyList, "tiersSeeMyList") { model.send(.opened) }
      let newList =
        startsOverInPlace
        ? SheetAction(TiersCopy.newList, "tiersNewList") { confirmingDrop = true } : nil
      return .page(primary: primary, secondary: newList)
    }

    /// Under both lists, quieter than "Done": the next game, or Plus where it is sold.
    private func afterSideBySide(_ home: TiersHome) -> SheetAction? {
      switch home.newGame {
      case .free, .plus:
        SheetAction(TiersCopy.newGame, "tiersNewGame") { model.send(.newGameTapped) }
      case .locked:
        home.plus == .offered
          ? SheetAction(TiersCopy.seePlus, "tiersSeePlus") { showsPlus = true } : nil
      case .busy, .unpaired:
        nil
      }
    }

    private var goesBack: Bool {
      guard let shown else { return false }
      return shown.screen != .overview
    }

    private var droppable: Bool {
      guard let shown else { return false }
      return TiersMachine.droppable(shown) != nil
    }

    @ViewBuilder private var content: some View {
      switch model.state {
      case .idle, .loading:
        LoadingState()
      case .closed:
        EmptyState(symbol: "list.number", title: "Tier lists aren't here yet")
      case .failed:
        ErrorState { model.send(.appeared) }
      case .shown(let shown):
        page(shown, sending: false)
      case .sending(let shown):
        page(shown, sending: true)
      }
    }

    @ViewBuilder private func page(_ shown: TiersShown, sending: Bool) -> some View {
      if case .waiting(let game) = shown.screen, shown.failure == nil {
        // Alone, so the sheet centres the waiting state between the bar and the actions.
        TiersWaitingPage(model: model, game: game, partner: partner)
      } else {
        stacked(shown, sending: sending)
      }
    }

    private func stacked(_ shown: TiersShown, sending: Bool) -> some View {
      VStack(alignment: .leading, spacing: Space.l) {
        if let failure = shown.failure {
          ErrorLine(TiersCopy.failure(failure, offersPlus: shown.home.offersPlus))
        }
        switch shown.screen {
        case .overview:
          TiersOverview(model: model, shown: shown, partner: partner) { showsPlus = true }
        case .themes:
          TiersThemes(model: model, home: shown.home) { showsPlus = true }
        case .templates:
          TiersTemplates(model: model, library: shown.library)
        case .makeTheme(let draft):
          TiersThemeEditor(model: model, draft: draft, library: shown.library, sending: sending)
        case .ranking(_, let board):
          TiersRankPage(model: model, board: board)
        case .guessing(let game, _, let guesses):
          TiersGuessPage(
            model: model, game: game, guesses: guesses, partner: partner, sending: sending)
        case .waiting(let game):
          TiersWaitingPage(model: model, game: game, partner: partner)
        case .sideBySide(let game):
          TiersSideBySide(
            model: model, game: game, home: shown.home, partner: partner,
            openPlus: { showsPlus = true })
        case .together(let game, let board, _):
          TiersTogetherPage(model: model, game: game, board: board, partner: partner)
        }
      }
      .disabled(sending)
    }
  }

  /// What a page pins at the sheet's bottom, and the bar over it. A board page's bar names what is
  /// ranked, so the board keeps the rest of the height.
  private struct PinnedActions {
    let barTitle: String
    let barSubtitle: String?
    let scrolls: Bool
    let primary: SheetAction
    let secondary: SheetAction?

    static func board(title: String, subtitle: String, primary: SheetAction) -> PinnedActions {
      PinnedActions(
        barTitle: title, barSubtitle: subtitle, scrolls: false, primary: primary, secondary: nil)
    }

    static func page(primary: SheetAction, secondary: SheetAction?) -> PinnedActions {
      PinnedActions(
        barTitle: TiersCopy.title, barSubtitle: nil, scrolls: true, primary: primary,
        secondary: secondary)
    }
  }

  private struct SheetAction {
    let title: String
    let identifier: String
    let isEnabled: Bool
    let send: () -> Void

    init(
      _ title: String, _ identifier: String, isEnabled: Bool = true,
      send: @escaping () -> Void
    ) {
      self.title = title
      self.identifier = identifier
      self.isEnabled = isEnabled
      self.send = send
    }
  }

  /// The game going on, or how tier lists work and the themes to start one with in a tap; what the
  /// pair's plan allows, their own themes, and every finished game.
  struct TiersOverview: View {
    let model: TiersModel
    let shown: TiersShown
    let partner: String
    let openPlus: () -> Void

    private var home: TiersHome { shown.home }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
        if home.current == nil {
          TiersHowItWorks(partner: partner)
        }
        current
        plan
        if home.current == nil, home.newGame != .unpaired, !home.shownThemes.isEmpty {
          TiersThemeGrid(model: model, home: home, openPlus: openPlus)
        }
        past
      }
    }

    /// The game going on as the sheet's first page: both boards as its picture, where it stands,
    /// and the game's name. Rank is the sheet's primary at the bottom.
    @ViewBuilder private var current: some View {
      if let game = home.current {
        GameIntro(TiersCopy.card(home, partner: partner).line) {
          TiersPairArt(partner: partner)
        } detail: {
          Chip(game.theme.title, style: .honey)
        }
      }
    }

    /// What this pair may start now, said plainly.
    @ViewBuilder private var plan: some View {
      if let line = TiersCopy.plan(home) {
        planLine(line)
      }
      if home.newGame == .locked, home.plus == .offered {
        PrimaryButton(TiersCopy.seePlus, action: openPlus)
      }
    }

    private func planLine(_ text: String) -> some View {
      Text(text)
        .font(.ourioCallout)
        .foregroundStyle(Ink.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var past: some View {
      if !home.past.isEmpty {
        GroupedSection(header: TiersCopy.pastGames) {
          ForEach(home.past) { game in
            Button {
              model.send(.pastTapped(game.id))
            } label: {
              Row("\(game.emoji) \(TiersCopy.past(game))") { RowChevron() }
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityIdentifier("tiersPast-\(game.id)")
          }
        }
      }
    }
  }

  /// The first page of tier lists while no game is on: two lists in miniature, the result, as its
  /// picture, and one line on how a game goes. A theme picked under it starts one.
  struct TiersHowItWorks: View {
    let partner: String

    var body: some View {
      GameIntro(TiersCopy.howLine(partner: partner)) {
        TiersPairArt(partner: partner)
      }
    }
  }

  /// Tier lists' picture: two lists in miniature, mine and the partner's, under their names.
  struct TiersPairArt: View {
    let partner: String

    var body: some View {
      HStack(alignment: .top, spacing: Space.l) {
        side(TiersCopy.you, lanes: Self.mine)
        side(TiersCopy.shortName(partner), lanes: Self.theirs)
      }
      .gameArtCard()
    }

    private func side(_ name: String, lanes: [RankBoardThumbnail.Lane]) -> some View {
      VStack(spacing: Space.xs) {
        RankBoardThumbnail(lanes)
        Text(name)
          .font(.ourioMicro)
          .foregroundStyle(Ink.textSecondary)
          .lineLimit(1)
      }
    }

    static let mine: [RankBoardThumbnail.Lane] = [
      .init("S", tint: TierTint.color(.s), emoji: ["🍕", "🍣"]),
      .init("A", tint: TierTint.color(.a), emoji: ["🌮"]),
      .init("B", tint: TierTint.color(.b), emoji: ["🥗"]),
      .init("C", tint: TierTint.color(.c), emoji: ["🍜"]),
    ]

    private static let theirs: [RankBoardThumbnail.Lane] = [
      .init("S", tint: TierTint.color(.s), emoji: ["🍕"]),
      .init("A", tint: TierTint.color(.a), emoji: ["🍜", "🌮"]),
      .init("B", tint: TierTint.color(.b), emoji: ["🍣"]),
      .init("C", tint: TierTint.color(.c), emoji: ["🥗"]),
    ]
  }

  /// The ready themes as picture cards, a tap on one starts a game; a theme the plan doesn't open
  /// wears "Plus" and opens the Plus sheet, or isn't shown where Plus can't be bought. Then the
  /// pair's own themes and the way to make one.
  struct TiersThemeGrid: View {
    let model: TiersModel
    let home: TiersHome
    let openPlus: () -> Void

    private var themes: [ThemeEntry] { home.shownThemes }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader(TiersCopy.themesTitle)
        ItemGrid {
          ForEach(themes) { theme in
            TiersThemeTile(theme: theme, needsPlus: !home.canStart(theme.slug)) {
              tapped(theme.slug)
            }
            .accessibilityIdentifier("tiersTheme-\(theme.slug)")
          }
        }
        TiersOwnThemesEntry(model: model, home: home, openPlus: openPlus)
      }
    }

    private func tapped(_ slug: String) {
      if home.canStart(slug) {
        model.send(.themeChosen(slug))
      } else {
        openPlus()
      }
    }
  }

  /// A theme to start a game with in a tap: its picture on a low band, so several fit one screen,
  /// over its name and how many cards it has.
  struct TiersThemeTile: View {
    let theme: ThemeEntry
    let needsPlus: Bool
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
      Button(action: open) {
        VStack(alignment: .leading, spacing: Space.s) {
          RankEmoji(theme.emoji)
            .frame(maxWidth: .infinity)
            .frame(height: Size.button)
            .wellSurface()
            .overlay(alignment: .topTrailing) {
              if needsPlus {
                Chip("Plus", style: .honey)
                  .padding(Space.xs)
              }
            }
          VStack(alignment: .leading, spacing: Space.xxs) {
            Text(theme.title)
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
              // At accessibility sizes one line holds a few letters of a name.
              .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            Text(TiersCopy.cardCount(theme.cards))
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
          }
        }
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .contentShape(.rect)
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityElement(children: .combine)
      .accessibilityHint(needsPlus ? TiersCopy.opensPlus : TiersCopy.startsAGame)
    }
  }

  /// The theme packs this pair may play now. A Plus pack without Plus wears a "Plus" chip and
  /// opens the Plus sheet; where Plus can't be bought it isn't shown.
  struct TiersThemes: View {
    let model: TiersModel
    let home: TiersHome
    let openPlus: () -> Void

    private var packs: [PackEntry] { home.shownPacks }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(TiersCopy.pickTitle)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        if let line = TiersCopy.pickLine(home) {
          Text(line)
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(packs) { pack in
          GroupedSection(header: header(pack)) {
            ForEach(pack.themes) { theme in
              Button {
                if home.canStart(theme.slug) {
                  model.send(.themeChosen(theme.slug))
                } else {
                  openPlus()
                }
              } label: {
                Row("\(theme.emoji) \(theme.title)", detail: TiersCopy.cardCount(theme.cards)) {
                  if home.canStart(theme.slug) {
                    RowChevron()
                  } else {
                    Chip("Plus", style: .honey)
                  }
                }
              }
              .buttonStyle(RowButtonStyle())
              .accessibilityIdentifier("tiersTheme-\(theme.slug)")
            }
          }
        }
        TiersOwnThemesEntry(model: model, home: home, openPlus: openPlus)
      }
    }

    private func header(_ pack: PackEntry) -> String {
      TiersCopy.packHeader(pack, home: home)
    }
  }

  /// The pair's own themes, and the way to make one (Plus).
  struct TiersOwnThemesEntry: View {
    let model: TiersModel
    let home: TiersHome
    let openPlus: () -> Void

    var body: some View {
      ownThemes
      makeYourOwn
    }

    /// The pair's own themes: a tap starts a game (Plus); "Change theme" opens the editor.
    @ViewBuilder private var ownThemes: some View {
      if !home.shownOwnThemes.isEmpty {
        GroupedSection(header: TiersCopy.ownThemes) {
          ForEach(home.shownOwnThemes) { theme in
            Button {
              if home.canStart(theme.id) {
                model.send(.themeChosen(theme.id))
              } else {
                openPlus()
              }
            } label: {
              Row("\(theme.emoji) \(theme.title)", detail: TiersCopy.cardCount(theme.cards.count)) {
                if home.canStart(theme.id) {
                  RowChevron()
                } else {
                  Chip("Plus", style: .honey)
                }
              }
            }
            .buttonStyle(RowButtonStyle())
            .contextMenu {
              Button(TiersCopy.editTheme) { model.send(.ownThemeTapped(.edit(theme.id))) }
            }
            .accessibilityAction(named: TiersCopy.editTheme) {
              model.send(.ownThemeTapped(.edit(theme.id)))
            }
          }
        }
        if home.plus == .active {
          FlowRow {
            ForEach(home.ownThemes) { theme in
              PillButton("\(TiersCopy.editTheme): \(theme.title)", symbol: "pencil") {
                model.send(.ownThemeTapped(.edit(theme.id)))
              }
            }
          }
        }
      }
    }

    /// Never blank: from a ready theme, or from the card library. Without Plus, the Plus sheet.
    @ViewBuilder private var makeYourOwn: some View {
      if home.offersPlus {
        GroupedSection(header: TiersCopy.makeYourOwn) {
          makeRow(TiersCopy.startFromTheme, start: .templates)
          makeRow(TiersCopy.fromLibrary, start: .library)
        }
      }
    }

    private func makeRow(_ title: String, start: OwnThemeStart) -> some View {
      Button {
        if home.plus == .active {
          model.send(.ownThemeTapped(start))
        } else {
          openPlus()
        }
      } label: {
        Row(title) {
          if home.plus == .active {
            RowChevron()
          } else {
            Chip("Plus", style: .honey)
          }
        }
      }
      .buttonStyle(RowButtonStyle())
    }

  }

  /// My list is in; the partner's isn't yet. "Done" and "Change my list" are the sheet's.
  struct TiersWaitingPage: View {
    let model: TiersModel
    let game: TierGame
    let partner: String

    var body: some View {
      EmptyState(title: TiersCopy.waitingTitle) {
        TiersWaitingArt(partner: partner)
          .gameArtCard()
      } actions: {
        // In the actions' column, which keeps its order and spacing, so the line can keep every
        // word under the taller art instead of cutting off.
        Text(TiersCopy.waitingLine(partner: partner))
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        TiersBothStates(partner: partner)
          .padding(.top, Space.s)
      }
    }
  }

  /// Where each of the two stands, one short line each, as on the quiz's saved page.
  struct TiersBothStates: View {
    let partner: String

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        line(TiersCopy.yourListIn, symbol: "checkmark.circle.fill", tint: .sage)
        line(
          TiersCopy.stillRanking(partner: partner), symbol: "ellipsis.circle.fill", tint: .blushPink
        )
      }
      .accessibilityElement(children: .combine)
    }

    private func line(_ label: String, symbol: String, tint: Color) -> some View {
      Label {
        Text(label)
          .font(.ourioCallout)
          .foregroundStyle(Ink.text)
          .fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: symbol)
          .foregroundStyle(tint)
      }
    }
  }

  /// Both people's lists as two small boards, each under its owner's name: mine full, the
  /// partner's still empty.
  struct TiersWaitingArt: View {
    let partner: String

    var body: some View {
      HStack(alignment: .top, spacing: Space.xl) {
        side(TiersCopy.you, lanes: TiersPairArt.mine)
        side(TiersCopy.shortName(partner), lanes: Self.empty)
      }
      .accessibilityHidden(true)
    }

    private func side(_ name: String, lanes: [RankBoardThumbnail.Lane]) -> some View {
      VStack(spacing: Space.xs) {
        RankBoardThumbnail(lanes)
        Text(name)
          .font(.ourioMicro)
          .foregroundStyle(Ink.textSecondary)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity)
    }

    private static let empty: [RankBoardThumbnail.Lane] = [TierRow.s, .a, .b, .c].map {
      .init($0.letter, tint: TierTint.color($0), emoji: [])
    }
  }
#endif
