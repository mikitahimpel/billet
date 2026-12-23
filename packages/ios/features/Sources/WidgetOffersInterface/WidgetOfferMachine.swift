import BilletKit
import Wire

/// The widget offers on Home: at most one per open, each at most once on this phone. An offer is a
/// card the person acts on; the how-to opens only from its button, never by itself.
public enum WidgetOfferMachine: Machine {
  public enum State: Equatable, Sendable {
    /// Nothing on screen; the next settled Home may bring an offer.
    case watching(done: Set<WidgetOffer>)
    /// The card is on Home. `done` already holds it: shown counts, acted on or not.
    case offering(WidgetOfferShown, done: Set<WidgetOffer>)
    /// The how-to sheet is up, opened from the card.
    case explaining(WidgetOfferShown, done: Set<WidgetOffer>)
    /// An offer was closed in this open; nothing more until the app has been away.
    case rested(done: Set<WidgetOffer>)
  }

  public enum Event: Equatable, Sendable {
    /// Home came to the front, signed in and clear, and has settled.
    case homeSettled(WidgetOfferMoment)
    /// The card's "Show me how".
    case howToOpened
    /// The card's close.
    case dismissed
    /// The how-to sheet closed, by its close button or a swipe down.
    case howToClosed
    /// The app went to the background.
    case backgrounded
  }

  public enum Output: Equatable, Sendable {
    case remember(Set<WidgetOffer>)
    /// `TipShown`, `TipAction` or `TipDismissed`, with the offer's id.
    case report(ClientEventName, WidgetOffer)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    let unchanged: (State, [Output]) = (state, [])
    switch state {
    case .watching(let done):
      switch event {
      case .homeSettled(let moment):
        guard let shown = moment.pick(done: done) else { return unchanged }
        let now = done.union([shown.offer])
        return (.offering(shown, done: now), [.remember(now), .report(.tipShown, shown.offer)])
      // Rejected: no card is on screen to open or close.
      case .howToOpened, .dismissed, .howToClosed, .backgrounded: return unchanged
      }

    case .offering(let shown, let done):
      switch event {
      case .howToOpened:
        return (.explaining(shown, done: done), [.report(.tipAction, shown.offer)])
      case .dismissed:
        return (.rested(done: done), [.report(.tipDismissed, shown.offer)])
      // The card was seen; it isn't shown again on the next open.
      case .backgrounded:
        return (.watching(done: done), [])
      // Rejected: one offer per open; no sheet is up to close.
      case .homeSettled, .howToClosed: return unchanged
      }

    case .explaining(_, let done):
      switch event {
      case .howToClosed:
        return (.rested(done: done), [])
      // Rejected: the sheet stays while the person is in Settings adding the widget; the card is
      // gone.
      case .homeSettled, .howToOpened, .dismissed, .backgrounded: return unchanged
      }

    case .rested(let done):
      switch event {
      case .backgrounded:
        return (.watching(done: done), [])
      // Rejected: this open had its offer.
      case .homeSettled, .howToOpened, .dismissed, .howToClosed: return unchanged
      }
    }
  }
}

extension WidgetOfferMachine.State {
  /// The card on Home.
  public var card: WidgetOfferShown? {
    switch self {
    case .offering(let shown, _): shown
    case .watching, .explaining, .rested: nil
    }
  }

  /// The how-to sheet.
  public var howTo: WidgetOfferShown? {
    switch self {
    case .explaining(let shown, _): shown
    case .watching, .offering, .rested: nil
    }
  }

  /// An offer has this open: the card or its how-to.
  public var holdsTheOpen: Bool {
    switch self {
    case .offering, .explaining, .rested: true
    case .watching: false
    }
  }
}
