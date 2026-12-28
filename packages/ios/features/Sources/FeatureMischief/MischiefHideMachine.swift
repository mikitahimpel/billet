import BilletKit
import Foundation
import MischiefInterface

/// The hider choosing the room, the spot the toy mouse goes to and the clue that goes with it.
public enum MischiefHideMachine: Machine {
  public struct Draft: Equatable, Sendable {
    /// The room the spot is in, or the one shown first while none is picked.
    public private(set) var room: MischiefRoom
    /// Always in `room`.
    public private(set) var spot: MischiefSpot?
    public var line: String

    public init(room: MischiefRoom = .living, spot: MischiefSpot? = nil, line: String = "") {
      self.room = room
      self.spot = spot?.room == room ? spot : nil
      self.line = line
    }

    public var canHide: Bool { spot != nil }

    fileprivate mutating func pick(_ next: MischiefSpot) {
      room = next.room
      spot = next
    }
  }

  public enum State: Equatable, Sendable {
    case closed
    case choosing(Draft)
  }

  public enum Event: Equatable, Sendable {
    /// Opens with the room on screen first.
    case opened(MischiefRoom)
    case picked(MischiefSpot)
    case wrote(String)
    case submitted
    case cancelled
  }

  public enum Output: Equatable, Sendable {
    /// The partner's phone hears it through the journal.
    case hide(spot: MischiefSpot, line: String?)
  }

  public static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
    switch (state, event) {
    case (.closed, .opened(let room)):
      return (.choosing(Draft(room: room)), [])

    case (.choosing(var draft), .picked(let spot)):
      draft.pick(spot)
      return (.choosing(draft), [])

    case (.choosing(var draft), .wrote(let text)):
      draft.line = MischiefLine.clip(text)
      return (.choosing(draft), [])

    case (.choosing(let draft), .submitted):
      guard let spot = draft.spot else { return (state, []) }
      return (.closed, [.hide(spot: spot, line: MischiefLine.clean(draft.line))])

    case (.choosing, .cancelled):
      return (.closed, [])

    case (.closed, .picked), (.closed, .wrote), (.closed, .submitted),
      (.closed, .cancelled), (.choosing, .opened):
      return (state, [])
    }
  }
}
