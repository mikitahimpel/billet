import DrawInterface
import Foundation
import Persistence
import Transport
import Wire

/// Fetches unseen notes, saves the partner's newest drawing for the widgets and every drawing for the Messages
/// stickers, and registers APNs tokens.
@MainActor
public struct DrawingSync {
  let api: APIClient
  let accounts: AccountStore
  let defaults: UserDefaults
  /// Reloads the timelines of one widget kind.
  let reloadWidgets: @MainActor (String) -> Void

  public static let cursorKey = "drawings.lastSeq"

  public init(
    api: APIClient, accounts: AccountStore, defaults: UserDefaults,
    reloadWidgets: @escaping @MainActor (String) -> Void
  ) {
    self.api = api
    self.accounts = accounts
    self.defaults = defaults
    self.reloadWidgets = reloadWidgets
  }

  public func fetchLatest() async {
    let viewer = (try? accounts.load())?.record.userID
    var after = defaults.object(forKey: Self.cursorKey) as? Int
    var newest: LatestDrawing?
    while let page = try? await api.listNotes(after), let last = page.lastSeq {
      for entry in page.notes {
        if let drawing = LatestDrawing(entry.note, seq: entry.seq, viewer: viewer) {
          newest = drawing
        }
      }
      saveStickers(page.notes.map(\.note))
      after = last
      defaults.set(last, forKey: Self.cursorKey)
    }
    save(newest)
  }

  /// A note that came over the socket while the app was open.
  public func received(_ note: Wire.Note, seq: Int) {
    saveStickers([note])
    save(LatestDrawing(note, seq: seq, viewer: (try? accounts.load())?.record.userID))
  }

  private func saveStickers(_ notes: [Wire.Note]) {
    guard StickerDrawings.save(notes) else { return }
    SharedFile.flush()
  }

  private func save(_ drawing: LatestDrawing?) {
    guard let drawing, drawing.saveIfNewer() else { return }
    LatestDrawing.widgetKinds.forEach(reloadWidgets)
  }

  /// Sends the server any APNs token it does not have yet: the alert token and the Live Activity push-to-start
  /// token. The widgets' token follows the widget being placed (`syncWidgetToken`).
  public func registerPushTokens() async {
    let tokens = PushTokens.load()
    #if DEBUG
      let environment = ApnsEnvironment.sandbox
    #else
      let environment = ApnsEnvironment.production
    #endif
    if let alert = tokens.alert, alert != tokens.registeredAlert,
      (try? await api.registerPushToken(
        .init(kind: .alert, environment: environment, token: PushToken(alert)))) != nil
    {
      PushTokens.update { $0.registeredAlert = alert }
    }
    if let start = tokens.liveActivity, start != tokens.registeredLiveActivity,
      (try? await api.registerPushToken(
        .init(
          kind: .liveactivity, environment: environment,
          token: PushToken(start)))) != nil
    {
      PushTokens.update { $0.registeredLiveActivity = start }
    }
  }

  /// While a Drawing widget is `placed`, the server has its token; once none is, the server forgets it. What the
  /// server holds is the yes or no the partner's canvas shows (`PairResponse.partnerHasDrawingWidget`).
  public func syncWidgetToken(placed: Bool) async {
    let tokens = PushTokens.load()
    switch WidgetTokenStep.next(
      placed: placed, token: tokens.widget, registered: tokens.registeredWidget)
    {
    case .register(let widget):
      let request = RegisterPushTokenRequest(
        kind: .widget, environment: Self.environment, token: PushToken(widget))
      guard (try? await api.registerPushToken(request)) != nil else { return }
      PushTokens.update { $0.registeredWidget = widget }
    case .forget:
      guard (try? await api.forgetPushToken(.widget)) != nil else { return }
      PushTokens.update { $0.registeredWidget = nil }
    case .nothing:
      return
    }
  }

  private static var environment: ApnsEnvironment {
    #if DEBUG
      .sandbox
    #else
      .production
    #endif
  }
}
