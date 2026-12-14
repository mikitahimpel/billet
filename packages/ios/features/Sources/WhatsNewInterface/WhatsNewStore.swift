import BilletKit

public typealias WhatsNewStore = Store<WhatsNewMachine>

extension Store where M == WhatsNewMachine {
  /// Reads the last seen version from `memory` and decides at once, before Home is drawn.
  public static func whatsNew(
    current: AppVersion, onboarded: Bool, memory: WhatsNewMemory,
    releases: [WhatsNewRelease] = WhatsNewCatalog.releases
  ) -> WhatsNewStore {
    let store = WhatsNewStore(initial: .initial) { output in
      switch output {
      case .remember(let version):
        memory.save(version)
        return nil
      }
    }
    let launch = WhatsNewLaunch(
      current: current, lastSeen: memory.load(), onboarded: onboarded, releases: releases)
    store.send(.launched(launch))
    return store
  }
}
