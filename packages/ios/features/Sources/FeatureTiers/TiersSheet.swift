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

  /// The game going on, a new game or the Plus offer, and every finished game.
  struct TiersOverview: View {
    let model: TiersModel
    let shown: TiersShown
    let partner: String
    let openPlus: () -> Void

    private var home: TiersHome { shown.home }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.l) {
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
        newGame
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

    @ViewBuilder private var newGame: some View {
      switch home.newGame {
      case .free, .plus:
        PrimaryButton(TiersCopy.newGame) { model.send(.newGameTapped) }
          .accessibilityIdentifier("tiersNewGame")
      case .locked:
        if home.plus == .offered {
          Text(TiersCopy.plusLine)
            .font(.ourioBody)
            .foregroundStyle(Ink.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
          PrimaryButton(TiersCopy.seePlus, action: openPlus)
        }
      case .busy, .unpaired:
        EmptyView()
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
        ownThemes
        makeYourOwn
      }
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

    private func header(_ pack: PackEntry) -> String {
      home.newGame == .free && pack.access == .starter ? TiersCopy.freeHeader : pack.title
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
