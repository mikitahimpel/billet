#if canImport(UIKit)
  import BilletKit
  import Design
  import SwiftUI
  import TiersInterface

  /// Tier lists' card on the Us tab. Before the server answers it draws what it showed last launch,
  /// or its placeholder on a phone that has never asked, at its full height; a phone tier lists are
  /// closed to draws nothing. The app sends `.appeared`: a card that draws nothing has no `.task`
  /// that would run.
  public struct TiersCard: View {
    let model: TiersModel
    let partner: String
    let open: () -> Void
    let invite: () -> Void

    public init(
      model: TiersModel, partner: String?, open: @escaping () -> Void,
      invite: @escaping () -> Void
    ) {
      self.model = model
      self.partner = partner ?? TiersCopy.fallbackPartner
      self.open = open
      self.invite = invite
    }

    public var body: some View {
      let face = model.face(live: liveWords)
      card(face)
        .onChange(of: face, initial: true) { _, face in model.remember(face) }
    }

    private var liveWords: CardWords? {
      guard let shown = model.state.shown else { return nil }
      let text = TiersCopy.card(shown.home, partner: partner)
      return CardWords(
        status: text.line, step: text.button, yourTurn: Self.yourTurn(shown.home),
        invites: text.action == .invite)
    }

    @ViewBuilder private func card(_ face: CardFace) -> some View {
      switch face {
      case .live(let words), .remembered(let words):
        ModuleCard(
          TiersCopy.title, status: words.status, step: words.step, yourTurn: words.yourTurn
        ) {
          if words.invites { invite() } else { open() }
        } art: {
          TiersCardArt()
        }
        .accessibilityIdentifier("tiersCard")
      case .placeholder:
        ModuleCard.placeholder(TiersCopy.title) { TiersCardArt() }
          .accessibilityIdentifier("tiersCard")
      case .failed:
        ModuleCard(TiersCopy.title, status: "Couldn't load tier lists.", step: "Try again") {
          model.send(.appeared)
        } art: {
          TiersCardArt()
        }
        .accessibilityIdentifier("tiersCard")
      case .hidden:
        EmptyView()
      }
    }

    /// The partner started a game this phone hasn't ranked yet.
    private static func yourTurn(_ home: TiersHome) -> Bool {
      guard let game = home.current else { return false }
      return game.mine == nil && game.startedBy == .partner
    }
  }

  /// A ranked list: tier lists' mark.
  struct TiersCardArt: View {
    var body: some View {
      RowIcon(symbol: "list.number", tint: .honeyBright, size: ModuleCardMetrics.art, style: .clay)
    }
  }
#endif
