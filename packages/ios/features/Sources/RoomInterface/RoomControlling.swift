import DecorInterface
import Foundation
import GamesInterface
import KitchenInterface
import MischiefInterface
import Pet
import SchoolInterface

/// What happened in the room that the rest of the app acts on. The room writes to no store itself.
public enum RoomEvent: Equatable, Sendable {
  case catPetted
  /// A card on the board was tapped; it opens as a sheet.
  case pinOpened(UUID)
  /// The board's pencil was tapped: the couple wants to doodle.
  case drawAsked
  /// VoiceOver asked for her treats and games, which cost coins and so stay with the shell.
  case careAsked
  /// Back after hours away, and the partner cared for the cat meanwhile: what they did, oldest first. Sent once per
  /// homecoming, when the pair's journal has caught up.
  case partnerCared([LifeEvent])
  /// A touch while the pieces are being arranged.
  case decor(DecorGesture)
  /// Where the cat's spots are in the living room, sent when a piece changes them. Hiding and hunting read it.
  case spotsKnown(MischiefSpotMap)
  /// The piece the games live at (`RoomInput.play`) was tapped, or VoiceOver pressed it.
  case playOpened
  /// The room on screen has drawn whole: built, furnished, with her in it, and its pixels on screen. Sent each time
  /// the room's cover lifts, launch first.
  case drew(RoomScene)
  /// A dish was finished or tasted in the kitchen corner (docs/kitchen-cooking.md).
  case kitchen(KitchenEvent)
}

/// What the player did to the pieces in the room. A drag reports the snapped spot each time it
/// changes, so the shell holds the arrangement and the room only draws it.
public enum DecorGesture: Equatable, Sendable {
  case tapped(String)
  case tappedEmpty
  case dragBegan(String)
  case dragged(Placement)
  case dropped
  case cancelled
}

/// The room's commands. Every way in, apart from the host's input value.
@MainActor
public protocol RoomControlling: AnyObject {
  /// Taps and cat events, as they happen. One listener.
  var events: AsyncStream<RoomEvent> { get }
  /// A pet landed, from a tap, a widget or a treat: the cat purrs.
  func purr()
  /// A treat was bought: the cat ate.
  func feed()
  func appOpened()
  func play(_ game: MiniGame)
  /// Opens the kitchen corner to cook a recipe or taste a dish.
  func cook(_ order: KitchenOrder)
  /// What the table made of the dish the corner served.
  func kitchen(_ reply: KitchenReply)
  func endGame()
  /// Plays every animation in turn, naming each.
  func playAll()
  /// The cat watching a look for the hidden mouse.
  func mischief(_ cue: MischiefCue)
  /// The cat does a trick it was asked for, or the thing it does instead.
  func school(_ move: SchoolMove)
}

/// The cat as the screens outside the room see her: coarse, and changed at most once a second.
public struct CatStatus: Equatable, Sendable {
  /// Nil until her brain is running.
  public var needs: PetNeeds?
  public var mind: CatMind?
  /// What her sheet tells about her beyond her needs; nil until her brain is running.
  public var about: CatAbout?

  public init(needs: PetNeeds? = nil, mind: CatMind? = nil, about: CatAbout? = nil) {
    self.needs = needs
    self.mind = mind
    self.about = about
  }

  /// `needs` rounded to twentieths, so a small drift changes nothing outside the room.
  public init(rounding needs: PetNeeds?, mind: CatMind?, about: CatAbout? = nil) {
    let rounded = needs.map { needs in
      var out = needs
      for need in PetNeed.allCases { out[need] = (needs[need] * 20).rounded() / 20 }
      return out
    }
    self.init(needs: rounded, mind: mind, about: about)
  }
}

@MainActor
public protocol CatStatusProviding: AnyObject {
  var status: CatStatus { get }
}
