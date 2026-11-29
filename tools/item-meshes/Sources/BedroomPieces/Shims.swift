import DecorInterface
import Foundation
import RealityKit

// What the app's builder files (App/) take from the rest of the app: the baked shell's tags and the Labs switch
// for full-detail meshes. The pieces are built as a phone builds them with the room drawn live and Labs untouched.

struct ShellPart: Component {
  enum Shape {
    case box(size: SIMD3<Float>, radius: Float)
    case sphere
    case cylinder
  }

  let shape: Shape?
}

struct ShellLive: Component {}

extension Entity {
  func skipsForShell(_ material: some Material) -> Bool { false }
  func tagForShell(_ entity: Entity, _ material: some Material, _ shape: ShellPart.Shape?) {}
}

enum PerfLabMachine {
  enum Switch {
    case fullMeshes
  }

  struct State {
    static func saved(in defaults: UserDefaults) -> State { State() }
    func isOn(_ setting: Switch) -> Bool { false }
  }
}

/// The Bedroom's own furniture as the app builds it (`BedroomFurniture.build`), its origin on the floor under its
/// middle; nil for any other piece.
public func bedroomPiece(_ item: DecorItem) -> Entity? {
  BedroomFurniture.build(item)
}
