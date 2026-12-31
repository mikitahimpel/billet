import DecorInterface
import RealityKit
import UIKit

/// A soft dark patch on whatever she stands on, under her splats: RealityKit's grounding shadow is cast by meshes
/// only, so without it her splat body has nothing under it and looks to float. It follows her across the floor, onto
/// a rug's top and up onto a seat, and in a jump it stays on the surface below while it shrinks and fades with her
/// height. Unlit and alpha-blended, like the room's baked contact shadow, so it costs no light and no shadow pass.
struct CatContactShadow {
    /// Where the patch lies and how it looks.
    struct Placement: Equatable {
        var y: Float
        var spread: Float
        var opacity: Float
    }

    /// Above the surface, so the patch never flickers into it.
    static let lift: Float = 0.0015
    /// Her height above the surface at which the patch is smallest and faintest: a jump onto a seat peaks about
    /// that high above the line from takeoff to landing.
    static let fullHeight: Float = 0.12
    /// Its size and darkness at `fullHeight`, as shares of those under her feet.
    static let farSpread: Float = 0.55
    static let farOpacity: Float = 0.35
    /// Darkest at its middle, under her feet.
    static let opacity: Float = 0.42

    /// For her at `at` over `ground`, the height her origin has on the surface beneath her (`CatWalker.ground`),
    /// on that surface or the top of a flat piece on the floor above it (a rug). `standing` is how far above a
    /// surface the room stands her origin (`CatRoom.catLift`).
    static func placement(at: SIMD3<Float>, ground: Float, standing: Float, flats: [FlatSurface]) -> Placement {
        let beneath = Double(ground - standing)
        let surface = Float(
            FlatSurface.height(atX: Double(at.x), z: Double(at.z), floor: beneath, over: flats))
        let origin = at.y
        let height = max(origin - standing - surface, 0)
        let up = min(height / fullHeight, 1)
        return Placement(
            y: surface + lift,
            spread: 1 + (farSpread - 1) * up,
            opacity: opacity * (1 + (farOpacity - 1) * up))
    }

    /// Her footprint in the room at a cat scale of 1, along her body and across it.
    static let length: Float = 0.3
    static let width: Float = 0.17

    let entity: ModelEntity
    private var gate = ChangeGate<Pose>()
    private var opacityGate = ChangeGate<Float>()

    private struct Pose: Equatable {
        var at: SIMD3<Float>
        var heading: Float
        var spread: Float
    }

    /// Nil where the patch image cannot be made.
    init?(scale: Float) {
        guard let image = Self.image(),
            let texture = try? TextureResource(image: image, options: .init(semantic: .color))
        else { return nil }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        let mesh = MeshResource.generatePlane(width: Self.width * scale, depth: Self.length * scale)
        entity = ModelEntity(mesh: mesh, materials: [material])
    }

    /// Lays the patch under her at `at`, turned to `heading` (0 faces -z).
    mutating func update(at: SIMD3<Float>, heading: Float, placement: Placement) {
        let spot: SIMD3<Float> = [at.x, placement.y, at.z]
        if gate.passes(Pose(at: spot, heading: heading, spread: placement.spread)) {
            entity.position = spot
            entity.orientation = .y(heading)
            entity.scale = .init(repeating: placement.spread)
        }
        if opacityGate.passes(placement.opacity) {
            entity.components.set(OpacityComponent(opacity: placement.opacity / Self.opacity))
        }
    }

    /// A 64 x 64 radial falloff, warm near-black at its middle to clear at its rim.
    private static func image() -> CGImage? {
        let size = CGSize(width: 64, height: 64)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let shade = UIColor(hex: 0x29190F)
            let colors = [
                shade.withAlphaComponent(CGFloat(opacity)).cgColor,
                shade.withAlphaComponent(CGFloat(opacity) * 0.55).cgColor,
                shade.withAlphaComponent(0).cgColor,
            ] as CFArray
            guard
                let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1])
            else { return }
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.cgContext.drawRadialGradient(
                gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: size.width / 2,
                options: [])
        }.cgImage
    }
}
