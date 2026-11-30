import BilletKit

/// How the piece the games live at tells that something waits there.
public enum PlayLight: Equatable, Sendable {
  case off
  /// Something unseen, already looked at once: a low, steady glow.
  case quiet
  /// The first look at something new: the glow is up for a moment, then settles to `quiet`.
  case firstLook
}

/// The piece in the Living room the pair's games live at, as the room draws it.
public enum RoomPlay: Equatable, Sendable {
  /// No such place: the Labs switch is off, the piece is stored, or another room is shown.
  case none
  /// `piece` takes a tap and carries the light. `steady` holds the light at one level (Reduce Motion). `spoken` is
  /// what VoiceOver says waits there.
  case at(piece: String, light: PlayLight, steady: Bool, spoken: String)
}

/// What the partner did in the games that this phone has not looked at, and the light that tells it. Looking means
/// opening the place's sheet: everything it shows counts as seen. The first time the room is on screen with
/// something new, the light is up for ``firstLook``; after that it stays low until the sheet is opened. Each wait
/// carries an id, so a wait the room has since restarted is a legal event that changes nothing.
public enum PlayPlaceMachine: Machine {
  /// The low chest by the Living room's left wall. No cat spot or visit climbs it; it holds only the candle.
  public static let piece = "base-nightstand"
  public static let firstLook = Duration.seconds(5)
  /// Seen moves kept between launches. A game reports only its latest move, so older keys never come back.
  public static let remembered = 40

  /// One thing the partner did, as its game reports it: `key` names that move and no other.
  public struct News: Equatable, Hashable, Sendable {
    public let key: String
    public let line: String

    public init(key: String, line: String) {
      self.key = key
      self.line = line
    }
  }

  /// What the phone keeps between launches.
  public struct Memory: Equatable, Sendable, Codable {
    public var seen: [String]
    /// The sheet has shown its one-time line.
    public var explained: Bool

    public init(seen: [String] = [], explained: Bool = false) {
      self.seen = seen
      self.explained = explained
    }
  }

  public struct Context: Equatable, Sendable {
    public var memory: Memory
    /// What the games report now.
    public var news: [News]
    /// Unseen moves the light has already been up for.
    public var looked: Set<String>
    /// The Living room is on screen with nothing over it.
    public var shown: Bool
    public var wait: Int

    public init(
      memory: Memory = Memory(), news: [News] = [], looked: Set<String> = [], shown: Bool = false,
      wait: Int = 0
    ) {
      self.memory = memory
      self.news = news
      self.looked = looked
      self.shown = shown
      self.wait = wait
    }

    public var unseen: [News] { news.filter { !memory.seen.contains($0.key) } }
  }

  public enum State: Equatable, Sendable {
    /// Nothing unseen.
    case calm(Context)
    /// Something unseen that the room has not been on screen for yet.
    case fresh(Context)
    /// The first look: the light is up until wait `context.wait` ends.
    case looking(Context)
    /// Still unseen, and looked at once.
    case lingering(Context)
    /// The sheet is open. `explains`: its one-time line shows this time.
    case open(Context, explains: Bool)

    public var context: Context {
      switch self {
      case .calm(let c), .fresh(let c), .looking(let c), .lingering(let c), .open(let c, _): c
      }
    }

    public var light: PlayLight {
      switch self {
      case .calm, .open: .off
      case .fresh, .lingering: .quiet
      case .looking: .firstLook
      }
    }

    /// What waits, for VoiceOver; nil when nothing does.
    public var waiting: String? {
      switch self {
      case .calm, .open: nil
      case .fresh(let c), .looking(let c), .lingering(let c):
        c.unseen.map(\.line).joined(separator: ". ")
      }
    }
  }

  public enum Event: Equatable, Sendable {
    case news([News])
    case shown(Bool)
    case waited(Int)
    case opened
    case closed
  }

  public enum Output: Equatable, Sendable {
    /// Sleep ``PlayPlaceMachine/firstLook``, then send `.waited(id)`.
    case wait(Int)
    case remember(Memory)
  }

  public static func initial(_ memory: Memory) -> State { .calm(Context(memory: memory)) }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.open(var c, let explains), .news(let news)):
      c.news = news
      let seen = c.memory.seen
      c.memory.seen = remembering(news, after: seen)
      return (.open(c, explains: explains), c.memory.seen == seen ? [] : [.remember(c.memory)])

    case (.open(var c, let explains), .shown(let shown)):
      c.shown = shown
      return (.open(c, explains: explains), [])

    case (.open(let c, _), .closed):
      return settle(c, looking: false)

    case (.calm(var c), .opened), (.fresh(var c), .opened), (.looking(var c), .opened),
      (.lingering(var c), .opened):
      let explains = !c.memory.explained
      c.memory.explained = true
      c.memory.seen = remembering(c.news, after: c.memory.seen)
      c.looked = []
      return (.open(c, explains: explains), [.remember(c.memory)])

    case (.looking(let c), .waited(let id)) where id == c.wait:
      return (.lingering(c), [])

    case (.calm(var c), .news(let news)), (.fresh(var c), .news(let news)),
      (.lingering(var c), .news(let news)):
      c.news = news
      return settle(c, looking: false)

    case (.looking(var c), .news(let news)):
      c.news = news
      return settle(c, looking: true)

    case (.calm(var c), .shown(let shown)), (.fresh(var c), .shown(let shown)),
      (.lingering(var c), .shown(let shown)):
      c.shown = shown
      return settle(c, looking: false)

    case (.looking(var c), .shown(let shown)):
      c.shown = shown
      return settle(c, looking: shown)

    case (.calm, .waited), (.fresh, .waited), (.looking, .waited), (.lingering, .waited),
      (.open, .waited), (.open, .opened),
      (.calm, .closed), (.fresh, .closed), (.looking, .closed), (.lingering, .closed):
      return (state, [])
    }
  }

  /// Where the context leaves the light. `looking`: a first look is under way and goes on while nothing is new.
  private static func settle(_ context: Context, looking: Bool) -> (State, [Output]) {
    var c = context
    let unseen = Set(c.unseen.map(\.key))
    c.looked.formIntersection(unseen)
    guard !unseen.isEmpty else { return (.calm(c), []) }
    let unlooked = unseen.subtracting(c.looked)
    if !unlooked.isEmpty, c.shown {
      c.looked.formUnion(unlooked)
      c.wait += 1
      return (.looking(c), [.wait(c.wait)])
    }
    if !unlooked.isEmpty { return (.fresh(c), []) }
    return looking ? (.looking(c), []) : (.lingering(c), [])
  }

  /// `seen` with the keys of `news` added after it, keeping the latest ``remembered``.
  private static func remembering(_ news: [News], after seen: [String]) -> [String] {
    let added = news.map(\.key).filter { !seen.contains($0) }
    return Array((seen + added).suffix(remembered))
  }
}
