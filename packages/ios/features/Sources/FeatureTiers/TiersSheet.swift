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

    public init(model: TiersModel, partner: String?, plusSheet: @escaping () -> AnyView) {
      self.model = model
      self.partner = partner ?? TiersCopy.fallbackPartner
      self.plusSheet = plusSheet
    }

    public var body: some View {
      BilletSheet(TiersCopy.title) {
        content
      }
      .sheet(isPresented: $showsPlus, onDismiss: { model.send(.appeared) }, content: plusSheet)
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
      VStack(alignment: .leading, spacing: Space.l) {
        if let failure = shown.failure {
          ErrorLine(TiersCopy.failure(failure))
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
        case .ranking(let game, let board):
          TiersRankPage(
            model: model, game: game, board: board,
            droppable: TiersMachine.droppable(shown) != nil, sending: sending)
        case .guessing(let game, _, let guesses):
          TiersGuessPage(
            model: model, game: game, guesses: guesses, partner: partner, sending: sending)
        case .waiting(let game):
          TiersWaitingPage(
            model: model, game: game, partner: partner,
            droppable: TiersMachine.droppable(shown) != nil)
        case .sideBySide(let game):
          TiersSideBySide(
            model: model, game: game, home: shown.home, partner: partner,
            openPlus: { showsPlus = true })
        case .together(let game, let board, _):
          TiersTogetherPage(
            model: model, game: game, board: board, partner: partner, sending: sending)
        }
      }
      .disabled(sending)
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
        if home.current == nil, home.newGame != .unpaired {
          TiersThemeGrid(model: model, home: home, openPlus: openPlus)
        }
        past
      }
    }

    @ViewBuilder private var current: some View {
      if let game = home.current {
        ContentCard(
          "\(game.theme.emoji) \(game.theme.title)",
          subtitle: TiersCopy.card(home, partner: partner).line
        ) {
          PrimaryButton(game.mine == nil ? "Rank" : "See my list", fullWidth: false) {
            model.send(game.mine == nil ? .rankTapped : .opened)
          }
        }
        if TiersMachine.droppable(shown) != nil {
          SecondaryButton(TiersCopy.dropGame) { model.send(.dropTapped) }
        }
      }
    }

    /// What this pair may start now, said plainly.
    @ViewBuilder private var plan: some View {
      switch home.newGame {
      case .free:
        planLine(TiersCopy.freePlan)
      case .plus:
        planLine(TiersCopy.plusThemes)
      case .locked:
        if home.plus == .offered {
          planLine(TiersCopy.plusPlan)
          PrimaryButton(TiersCopy.seePlus, action: openPlus)
        }
      case .busy, .unpaired:
        EmptyView()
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
          }
        }
      }
    }
  }

  /// One line on how a game goes, over two lists in miniature: one picture of the result.
  struct TiersHowItWorks: View {
    let partner: String

    var body: some View {
      Card {
        VStack(alignment: .leading, spacing: Space.m) {
          HStack(alignment: .top, spacing: Space.l) {
            side(TiersCopy.you, lanes: Self.mine)
            side(TiersCopy.sentenceName(partner), lanes: Self.theirs)
          }
          .frame(maxWidth: .infinity)
          VStack(alignment: .leading, spacing: Space.xxs) {
            Text(TiersCopy.howTitle)
              .font(.ourioHeadline)
              .foregroundStyle(Ink.text)
            Text(TiersCopy.howLine(partner: partner))
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .accessibilityElement(children: .combine)
    }

    private func side(_ name: String, lanes: [RankBoardThumbnail.Lane]) -> some View {
      VStack(spacing: Space.xs) {
        RankBoardThumbnail(lanes)
        Text(name)
          .font(.ourioMicro)
          .foregroundStyle(Ink.textSecondary)
      }
    }

    private static let mine: [RankBoardThumbnail.Lane] = [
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
  /// wears "Plus" and opens the Plus sheet. Then the pair's own themes and the way to make one.
  struct TiersThemeGrid: View {
    let model: TiersModel
    let home: TiersHome
    let openPlus: () -> Void

    private var themes: [ThemeEntry] { home.packs.flatMap(\.themes) }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader(TiersCopy.themesTitle)
        ItemGrid {
          ForEach(themes) { theme in
            ItemCard(
              theme.title, subtitle: TiersCopy.cardCount(theme.cards), opens: theme.title,
              open: { tapped(theme.slug) }
            ) {
              RankEmoji(theme.emoji)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .wellSurface()
            } leadingBadge: {
              EmptyView()
            } trailingBadge: {
              if !home.canStart(theme.slug) {
                Chip("Plus", style: .honey)
              }
            } footer: {
              EmptyView()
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

  /// The theme packs this pair may play now. The free game shows the starter pack only; a Plus
  /// pack without Plus wears a "Plus" chip and opens the Plus sheet.
  struct TiersThemes: View {
    let model: TiersModel
    let home: TiersHome
    let openPlus: () -> Void

    private var packs: [PackEntry] {
      switch home.newGame {
      case .free:
        home.packs.filter { $0.access == .starter || home.plus == .offered }
      case .plus, .locked, .unpaired, .busy:
        home.packs
      }
    }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        PillButton("Back", symbol: "chevron.left") { model.send(.backTapped) }
        Text(TiersCopy.pickTitle)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        if home.newGame == .free {
          Text(TiersCopy.freeLine)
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
      home.newGame == .free && pack.access == .starter ? TiersCopy.freeHeader : pack.title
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
      if !home.ownThemes.isEmpty {
        GroupedSection(header: TiersCopy.ownThemes) {
          ForEach(home.ownThemes) { theme in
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
      if home.plus != .closed {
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

  /// My list is in; the partner's isn't yet.
  struct TiersWaitingPage: View {
    let model: TiersModel
    let game: TierGame
    let partner: String
    let droppable: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(TiersCopy.waitingTitle)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
        Text(TiersCopy.waitingLine(partner: partner))
          .font(.ourioBody)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        PrimaryButton("Done") { dismiss() }
        if game.state == .ranking {
          SecondaryButton(TiersCopy.changeList) { model.send(.changeListTapped) }
        }
        if droppable {
          SecondaryButton(TiersCopy.dropGame) { model.send(.dropTapped) }
        }
      }
    }
  }
#endif
