import Foundation
import Wire

/// One open socket. `messages` ends when the socket drops or closes.
public struct WebSocketConnection: Sendable {
  public var messages: AsyncStream<ServerMessage>
  public var send: @Sendable (ClientMessage) async throws(TransportError) -> Void
  public var close: @Sendable () async -> Void
  /// Returns once the server has answered; may wait forever on a dead socket.
  public var ping: @Sendable () async throws(TransportError) -> Void

  public init(
    messages: AsyncStream<ServerMessage>,
    send: @escaping @Sendable (ClientMessage) async throws(TransportError) -> Void,
    close: @escaping @Sendable () async -> Void,
    ping: @escaping @Sendable () async throws(TransportError) -> Void = {}
  ) {
    self.messages = messages
    self.send = send
    self.close = close
    self.ping = ping
  }
}

public struct WebSocketDependencies: Sendable {
  /// Opens a socket, returning once its handshake has finished.
  public var open: @Sendable () async throws(TransportError) -> WebSocketConnection
  public var sleep: @Sendable (Duration) async -> Void
  public var deliver: @Sendable (ServerMessage) async -> Void
  /// The factor each back-off delay is multiplied by, so that many clients do not retry in step.
  public var jitter: @Sendable () -> Double
  /// Each `Resume` also asks for `ActivityUnread`, the Inbox's unread count, whenever it changes.
  public var followsActivity: Bool
  /// The last reaction `rev` already held, read as each socket opens. A `Resume` that names one
  /// asks for every reaction change after it; `nil` follows none.
  public var lastReactionRev: @Sendable () async -> Int?
  /// The last cat journal `seq` already held, read as each socket opens. A `Resume` that names
  /// one asks for every journal entry after it, then each new one; `nil` follows none.
  public var lastCatSeq: @Sendable () async -> Int?
  /// Each `Resume` also asks for `ShopChanged`, the pair's shop, now and whenever it changes.
  public var followsShop: Bool
  /// Each `Resume` also asks for `ListsChanged`, the pair's lists, now and whenever they change.
  public var followsLists: Bool
  /// Each `Resume` also asks for `MoodChanged`: each member's latest check-in, then each new one.
  public var followsMoods: Bool
  /// Each `Resume` also asks for `GuessProgress` and `GuessRevealed`.
  public var followsGuess: Bool
  /// Each `Resume` also asks for `RiddleChanged`: each open draw-guess riddle, then each change.
  public var followsRiddle: Bool
  /// Each `Resume` also asks for `StreakChanged`: the pair's love streak now, then each change.
  public var followsStreak: Bool
  /// Each `Resume` also asks for `GameMoved` and the partner's `GameCursor`; nothing is replayed,
  /// so a game asks for its round over HTTP when it opens.
  public var followsGames: Bool

  public init(
    open: @escaping @Sendable () async throws(TransportError) -> WebSocketConnection,
    sleep: @escaping @Sendable (Duration) async -> Void,
    deliver: @escaping @Sendable (ServerMessage) async -> Void,
    jitter: @escaping @Sendable () -> Double = { Double.random(in: 0.8...1.2) },
    followsActivity: Bool = false,
    lastReactionRev: @escaping @Sendable () async -> Int? = { nil },
    lastCatSeq: @escaping @Sendable () async -> Int? = { nil },
    followsShop: Bool = false,
    followsLists: Bool = false,
    followsMoods: Bool = false,
    followsGuess: Bool = false,
    followsRiddle: Bool = false,
    followsStreak: Bool = false,
    followsGames: Bool = false
  ) {
    self.open = open
    self.sleep = sleep
    self.deliver = deliver
    self.jitter = jitter
    self.followsActivity = followsActivity
    self.lastReactionRev = lastReactionRev
    self.lastCatSeq = lastCatSeq
    self.followsShop = followsShop
    self.followsLists = followsLists
    self.followsMoods = followsMoods
    self.followsGuess = followsGuess
    self.followsRiddle = followsRiddle
    self.followsStreak = followsStreak
    self.followsGames = followsGames
  }
}
