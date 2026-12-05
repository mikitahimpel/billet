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
        ContentCard(TiersCopy.title, subtitle: text.line) {
          PrimaryButton(text.button, fullWidth: false) {
            switch text.action {
            case .invite: invite()
            case .open: open()
            }
          }
        }
        .accessibilityIdentifier("tiersCard")
      } else if case .failed = model.state {
        ContentCard(TiersCopy.title, subtitle: "Couldn't load tier lists.") {
          RetryButton(compact: true) { model.send(.appeared) }
        }
      }
    }
  }
#endif
