import BilletKit

/// What stands where the room is while the room is not drawn yet: at launch, coming back from a tab, a sheet or the
/// background, on a switch of rooms and after a rebuild. The room is never seen empty or half built; a cover stands
/// in until the room has drawn whole, then fades out over it (docs/scene-loading.md).
///
/// Each wait carries an id, so a wait or a fade a later cover has since replaced is a legal event that changes
/// nothing.
public enum RoomCoverMachine: Machine {
  /// The most the cover waits for the room. Past it the room shows as it is: a cover that never lifted would hide a
  /// room that works, its cat included.
  public static let longestWait = Duration.seconds(8)

  public enum Stand: Equatable, Sendable {
    /// A picture of the room as it was last drawn, where the room is drawn.
    case picture
    /// No picture of this room yet: the room fades in on the backdrop it is drawn over.
    case backdrop
  }

  public enum State: Equatable, Sendable {
    /// The room is drawn, with nothing over it.
    case live(wait: Int)
    /// The room cannot be seen; once it can, `stand` covers it until it has drawn.
    case away(Stand, wait: Int)
    /// On screen and covered by `stand` until the room has drawn whole, or `wait` ends.
    case waiting(Stand, wait: Int)
    /// The cover fades out over the drawn room.
    case lifting(Stand, wait: Int)

    /// What stands over the room now, if anything.
    public var stand: Stand? {
      switch self {
      case .live: nil
      case .away(let stand, _), .waiting(let stand, _), .lifting(let stand, _): stand
      }
    }

    public var isLifting: Bool {
      switch self {
      case .lifting: true
      case .live, .away, .waiting: false
      }
    }

    /// Whether the room's place is on screen: every state but `away`.
    public var isOnScreen: Bool {
      switch self {
      case .away: false
      case .live, .waiting, .lifting: true
      }
    }
  }

  public enum Event: Equatable, Sendable {
    /// The room went out of sight, or is about to be replaced (another room, a rebuild). `pictured` says whether a
    /// picture of it as it was is kept.
    case left(pictured: Bool)
    /// The picture kept is of another place, the World's rooms or Moments' board, with that tab's bars in it: the
    /// room coming in fades in on the backdrop instead.
    case pictureElsewhere
    /// The room can be seen again, or the new one is in the old one's place.
    case shown
    /// The room on screen has drawn whole.
    case drew
    case waited(Int)
    case faded(Int)
  }

  public enum Output: Equatable, Sendable {
    /// Sleep ``RoomCoverMachine/longestWait``, then send `.waited(id)`.
    case wait(Int)
    /// Fade the cover out, then send `.faded(id)`.
    case lift(Int)
  }

  /// At launch: the room is not there yet, and covered by its picture when one was kept.
  public static func launch(pictured: Bool) -> State {
    .away(pictured ? .picture : .backdrop, wait: 0)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.live(let wait), .left(let pictured)):
      return (.away(pictured ? .picture : .backdrop, wait: wait), [])

    case (.away(let stand, let wait), .left(let pictured)),
      (.waiting(let stand, let wait), .left(let pictured)),
      (.lifting(let stand, let wait), .left(let pictured)):
      return (.away(pictured ? .picture : stand, wait: wait), [])

    case (.away(_, let wait), .pictureElsewhere):
      return (.away(.backdrop, wait: wait), [])

    case (.away(let stand, let wait), .shown):
      return (.waiting(stand, wait: wait + 1), [.wait(wait + 1)])

    case (.waiting(let stand, let wait), .drew):
      return (.lifting(stand, wait: wait), [.lift(wait)])

    case (.waiting(let stand, let wait), .waited(let id)) where id == wait:
      return (.lifting(stand, wait: wait), [.lift(wait)])

    case (.lifting(_, let wait), .faded(let id)) where id == wait:
      return (.live(wait: wait), [])

    case (.live, .pictureElsewhere), (.live, .shown), (.live, .drew), (.live, .waited),
      (.live, .faded),
      (.away, .drew), (.away, .waited), (.away, .faded),
      (.waiting, .pictureElsewhere), (.waiting, .shown), (.waiting, .waited), (.waiting, .faded),
      (.lifting, .pictureElsewhere), (.lifting, .shown), (.lifting, .drew), (.lifting, .waited),
      (.lifting, .faded):
      return (state, [])
    }
  }
}
