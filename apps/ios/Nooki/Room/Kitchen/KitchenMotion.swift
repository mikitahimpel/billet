import RealityKit
import UIKit

/// A damped spring toward a target, stepped by the stage's frame: the kitchen's moving things follow the finger through
/// one, so they lag a little, overshoot a little and settle, as a real thing in the hand does.
struct Spring<Value: SIMD> where Value.Scalar == Float {
    var value: Value
    var velocity: Value = .zero
    var target: Value
    /// Per second squared per unit of distance; higher is snappier.
    var stiffness: Float = 260
    /// Per second; 2·√stiffness is critically damped, lower overshoots.
    var damping: Float = 22

    init(_ value: Value, stiffness: Float = 260, damping: Float = 22) {
        self.value = value
        target = value
        self.stiffness = stiffness
        self.damping = damping
    }

    mutating func step(_ dt: Float) {
        // Small steps keep a stiff spring stable over a long frame.
        let steps = max(Int((dt / (1.0 / 240)).rounded(.up)), 1)
        let h = dt / Float(steps)
        for _ in 0..<steps {
            let force = (target - value) * stiffness - velocity * damping
            velocity += force * h
            value += velocity * h
        }
    }

    var settled: Bool {
        let gap = target - value
        return (gap * gap).sum() < 1e-8 && (velocity * velocity).sum() < 1e-6
    }
}

/// One spring for a single number, as a one-lane vector.
typealias Spring1 = Spring<SIMD2<Float>>

extension Spring where Value == SIMD2<Float> {
    init(scalar: Float, stiffness: Float = 260, damping: Float = 22) {
        self.init(SIMD2(scalar, 0), stiffness: stiffness, damping: damping)
    }

    var x: Float {
        get { value.x }
        set { value.x = newValue }
    }

    var goal: Float {
        get { target.x }
        set { target = SIMD2(newValue, 0) }
    }
}

/// A thing thrown from one pose to another along an arc, landing with a squash: a slice falling off the knife, a part
/// flicked onto the plate, a pancake coming down.
@MainActor
struct Flight {
    let entity: Entity
    let from: Transform
    let to: Transform
    let duration: Float
    let height: Float
    /// Turns about x over the flight, for a flip.
    var spin: Float = 0
    var time: Float = 0

    init(_ entity: Entity, to: Transform, duration: Float = 0.45, height: Float = 0.02, spin: Float = 0) {
        self.entity = entity
        from = entity.transform
        self.to = to
        self.duration = duration
        self.height = height
        self.spin = spin
    }

    /// Moves it on; true once it has landed.
    mutating func step(_ dt: Float) -> Bool {
        time += dt
        let t = min(time / duration, 1)
        let eased = t * t * (3 - 2 * t)
        var pose = Transform()
        let arc = SIMD3<Float>(0, sin(t * .pi) * height, 0)
        pose.translation = simd_mix(from.translation, to.translation, SIMD3(repeating: eased)) + arc
        let turn = simd_quatf(angle: spin * 2 * .pi * eased, axis: [1, 0, 0])
        pose.rotation = simd_slerp(from.rotation, to.rotation, eased) * turn
        // A squash as it lands: flatter for a moment, then itself.
        let squash: Float = t > 0.85 ? 1 - 0.18 * sin((t - 0.85) / 0.15 * .pi) : 1
        let wide = 1 / squash.squareRoot()
        pose.scale = simd_mix(from.scale, to.scale, SIMD3(repeating: eased)) * SIMD3(wide, squash, wide)
        entity.transform = pose
        return t >= 1
    }
}

/// Small round bits that fly and fade: steam and smoke rising, batter and smoothie splashing, crumbs.
@MainActor
final class Puffs {
    private struct Bit {
        let entity: Entity
        var velocity: SIMD3<Float>
        var age: Float
        let life: Float
        let gravity: Float
        let grow: Float
    }

    private let root: Entity
    private var bits: [Bit] = []
    private static var meshes: [Float: MeshResource] = [:]

    init(under parent: Entity) {
        root = Entity()
        parent.addChild(root)
    }

    private static func sphere(_ radius: Float) -> MeshResource {
        if let mesh = meshes[radius] { return mesh }
        let mesh = MeshResource.generateSphere(radius: radius)
        meshes[radius] = mesh
        return mesh
    }

    /// Steam or smoke: rising slowly, growing, fading.
    func rise(at point: SIMD3<Float>, color: UInt32, size: Float = 0.006, count: Int = 1) {
        for _ in 0..<count {
            let jitter = SIMD3<Float>(.random(in: -0.006...0.006), 0, .random(in: -0.006...0.006))
            add(at: point + jitter, velocity: [.random(in: -0.004...0.004), .random(in: 0.025...0.04), 0], color: color,
                size: size, life: .random(in: 0.9...1.4), gravity: 0, grow: 1.6)
        }
    }

    /// Drops thrown out and falling: a splash.
    func splash(at point: SIMD3<Float>, color: UInt32, count: Int, speed: Float = 0.12, size: Float = 0.003) {
        for i in 0..<count {
            let a = Float(i) / Float(max(count, 1)) * 2 * .pi + .random(in: -0.3...0.3)
            let velocity = SIMD3<Float>(cos(a) * speed, .random(in: 0.12...0.22), sin(a) * speed)
            add(at: point, velocity: velocity, color: color, size: size, life: 0.6, gravity: 1.1, grow: 0)
        }
    }

    private func add(at point: SIMD3<Float>, velocity: SIMD3<Float>, color: UInt32, size: Float, life: Float,
                     gravity: Float, grow: Float) {
        let entity = ModelEntity(mesh: Self.sphere(size), materials: [Clay.matte(color, roughness: 0.9)])
        entity.position = point
        root.addChild(entity)
        bits.append(Bit(entity: entity, velocity: velocity, age: 0, life: life, gravity: gravity, grow: grow))
    }

    func update(_ dt: Float) {
        bits = bits.compactMap { bit in
            var bit = bit
            bit.age += dt
            guard bit.age < bit.life else {
                bit.entity.removeFromParent()
                return nil
            }
            bit.velocity.y -= bit.gravity * dt
            bit.entity.position += bit.velocity * dt
            let t = bit.age / bit.life
            bit.entity.scale = .init(repeating: 1 + bit.grow * t)
            bit.entity.components.set(OpacityComponent(opacity: 1 - t * t))
            return bit
        }
    }
}
