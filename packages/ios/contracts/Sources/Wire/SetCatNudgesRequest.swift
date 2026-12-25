/// Whether the caller wants the cat's nudges: a gentle push when the partner has been around and the
/// caller hasn't. The room keeps it per member; 204, or `.api(.notFound)` while unpaired.
public struct SetCatNudgesRequest: Codable, Hashable, Sendable {
  public let on: Bool

  public init(on: Bool) {
    self.on = on
  }
}
