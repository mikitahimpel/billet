import MischiefInterface
import RealityKit

/// The toy mouse of hide and seek, drawn in whichever room it is hidden in. One entity, moved between the rooms'
/// pivots; it draws nothing while there is no mouse to show.
@MainActor
final class ToyMouse {
    let root = Entity()
    private var built: MischiefMouse.Pose?

    /// Drawn larger than the bedroom's own toy so a tail reads at the size the room is on a phone.
    static let scale: Float = 1.6
    /// How far from the spot's point towards the room's middle it lies, so it is not under the cat sitting there.
    static let inset: Float = 0.07

    /// Stands it at `point` in `room`'s floor plane in `pose`, or takes it out with nil.
    func show(_ pose: MischiefMouse.Pose?, at point: SIMD3<Float>, in room: CatRoom?) {
        guard let pose, let room else {
            root.removeFromParent()
            return
        }
        if built != pose { build(pose, receiver: room.iblReceiver) }
        if root.parent !== room.pivot { room.pivot.addChild(root) }
        root.position = Self.inset(point)
    }

    static func inset(_ point: SIMD3<Float>) -> SIMD3<Float> {
        let flat = SIMD2(point.x, point.z)
        let length = simd_length(flat)
        guard length > inset else { return point }
        let moved = flat - flat / length * inset
        return [moved.x, point.y, moved.y]
    }

    private func build(_ pose: MischiefMouse.Pose, receiver: ImageBasedLightReceiverComponent?) {
        for child in Array(root.children) { child.removeFromParent() }
        let body = root.group()
        body.scale = .init(repeating: Self.scale)
        switch pose {
        case .out: Props.toyMouse(body, at: [0, 0.009, 0], rotation: .y(0.8))
        case .tail: tail(body)
        }
        if let receiver { root.forEachDescendant { $0.components.set(receiver) } }
        built = pose
    }

    /// Its back end and tail, the rest of it tucked out of sight.
    private func tail(_ parent: Entity) {
        let g = parent.group(rotation: .y(0.8))
        let grey = Clay.matte(0xB8B0A8, roughness: 1)
        let pink = Clay.matte(0xF3B0B0)
        g.sphere(0.012, grey, at: [0, 0.002, 0], scale: [1.2, 0.7, 1])
        g.cylinder(0.045, 0.0025, pink, at: [-0.032, 0.003, 0.006], rotation: .z(.pi / 2 - 0.1) * .x(0.3))
    }
}
