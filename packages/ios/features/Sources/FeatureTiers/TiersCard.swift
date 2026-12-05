#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// Tier lists' card on the Us tab. Draws nothing until the server has answered, so a phone tier
  /// lists are closed to never sees it. The app sends `.appeared`: a card that draws nothing has
  /// no `.task` that would run.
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
      if let shown = model.state.shown {
        let text = TiersCopy.card(shown.home, partner: partner)
        ModuleCard(
          TiersCopy.title, status: text.line, step: text.button,
          yourTurn: Self.yourTurn(shown.home)
        ) {
          switch text.action {
          case .invite: invite()
          case .open: open()
          }
        } art: {
          TiersCardArt()
        }
        .accessibilityIdentifier("tiersCard")
      } else if case .failed = model.state {
        ModuleCard(TiersCopy.title, status: "Couldn't load tier lists.", step: "Try again") {
          model.send(.appeared)
        } art: {
          TiersCardArt()
        }
      }
    }

    /// The partner started a game this phone hasn't ranked yet.
    private static func yourTurn(_ home: TiersHome) -> Bool {
      guard let game = home.current else { return false }
      return game.mine == nil && game.startedBy == .partner
    }
  }

  /// Tier lists in miniature: three lanes with a few cards on them.
  struct TiersCardArt: View {
    var body: some View {
      RankBoardThumbnail([
        .init("S", tint: TierTint.color(.s), emoji: ["🍕", "🍣"]),
        .init("A", tint: TierTint.color(.a), emoji: ["🌮"]),
        .init("B", tint: TierTint.color(.b), emoji: ["🥗", "🍜"]),
      ])
    }
  }
#endif
