import BilletKit
import Wire

public typealias WidgetOfferStore = Store<WidgetOfferMachine>

/// Where the offers already shown are kept. The app backs it with its preferences; tests with a
/// variable.
public struct WidgetOfferMemory: Sendable {
  public var load: @Sendable () -> Set<WidgetOffer>
  public var save: @Sendable (Set<WidgetOffer>) -> Void

  public init(
    load: @escaping @Sendable () -> Set<WidgetOffer>,
    save: @escaping @Sendable (Set<WidgetOffer>) -> Void
  ) {
    self.load = load
    self.save = save
  }
}

extension Store where M == WidgetOfferMachine {
  /// Starts from the offers `memory` already holds. `report` takes the tip events.
  public static func widgetOffers(
    memory: WidgetOfferMemory, report: @escaping @MainActor @Sendable (ClientEvent) -> Void
  ) -> WidgetOfferStore {
    WidgetOfferStore(initial: .watching(done: memory.load())) { output in
      switch output {
      case .remember(let done):
        memory.save(done)
      case .report(let name, let offer):
        await report(ClientEvent(name, detail: offer.rawValue))
      }
      return nil
    }
  }
}
