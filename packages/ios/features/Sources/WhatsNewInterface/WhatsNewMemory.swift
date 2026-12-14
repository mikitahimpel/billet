/// Where the last seen version is kept. The app backs it with its preferences; tests with a
/// variable.
public struct WhatsNewMemory: Sendable {
  public var load: @Sendable () -> AppVersion?
  public var save: @Sendable (AppVersion) -> Void

  public init(
    load: @escaping @Sendable () -> AppVersion?, save: @escaping @Sendable (AppVersion) -> Void
  ) {
    self.load = load
    self.save = save
  }
}
