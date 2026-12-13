import DecorInterface
import RealityKit
import RoomInterface
import SwiftUI

/// The piece the pair's games live at (`RoomInput.play`): its light, a tap on it, and where it is on screen for
/// VoiceOver. The piece itself is the player's, drawn by the decor stage wherever it stands.
extension RoomController {
    func showPlay(_ next: RoomPlay) {
        play = next
        switch next {
        case .none:
            playGlow.show(.off, steady: true)
        case .at(let piece, let light, let steady, _):
            if playGlow.entity.parent == nil { decorStage.root.addChild(playGlow.entity) }
            if let spot = PlayGlow.spot(of: piece, in: decor.layout) { playGlow.entity.position = spot }
            playGlow.show(light, steady: steady)
        }
    }

    /// The light follows the piece when the player moves it.
    func playPieceMoved() {
        guard case .at(let piece, _, _, _) = play, let spot = PlayGlow.spot(of: piece, in: decor.layout) else { return }
        playGlow.entity.position = spot
    }

    /// A tap anywhere on the Living room: one on the piece opens its games.
    func roomTapped(at point: CGPoint) {
        if game == nil, !decor.isArranging { current?.tapped(at: point) }
        guard case .at(let piece, _, _, _) = play, shown == .home, !decor.isArranging, game == nil,
              decorPiece(at: point) == piece
        else { return }
        emit.yield(.playOpened)
    }

    /// VoiceOver pressed the piece.
    func playPressed() { emit.yield(.playOpened) }

    /// The box round the points of a `size` screen that land on the piece, nil while the room can't tell (not drawn
    /// yet, or the piece out of sight). Samples a grid through the same test a tap uses, so the box is what a tap hits.
    func playFrame(in size: CGSize) -> CGRect? {
        guard case .at(let piece, _, _, _) = play, shown == .home, size.width > 0, size.height > 0 else { return nil }
        let cell = CGSize(width: size.width / CGFloat(PlayGlow.columns), height: size.height / CGFloat(PlayGlow.rows))
        var box: CGRect?
        for column in 0..<PlayGlow.columns {
            for row in 0..<PlayGlow.rows {
                let point = CGPoint(x: (CGFloat(column) + 0.5) * cell.width, y: (CGFloat(row) + 0.5) * cell.height)
                guard decorPiece(at: point) == piece else { continue }
                let hit = CGRect(origin: CGPoint(x: point.x - cell.width / 2, y: point.y - cell.height / 2), size: cell)
                box = box?.union(hit) ?? hit
            }
        }
        return box
    }
}

/// A warm point light low on the side of the piece that faces the room, eased between levels. Its own light, apart
/// from the candle on the same piece, so the news reads as the piece glowing rather than the flame flaring.
@MainActor
final class PlayGlow {
    /// The perf tiers that keep only the widest light leave the light by this name on: it is the news, and it is lit
    /// only while something waits.
    static let name = "play.glow"
    /// The screen sampled for VoiceOver's box: about 30 pt a cell on a phone.
    static let columns = 12
    static let rows = 26

    /// Lumens, against the candle's 450 over 0.6 m: the first look, the glow after it, and the one level Reduce
    /// Motion keeps.
    private static let raised: Float = 380
    private static let quiet: Float = 120
    private static let steady: Float = 180
    private static let radius: Float = 0.3
    private static let colour = UIColor(hex: 0xFFB066)
    /// How far off the piece's middle towards the room, and how high, in metres.
    private static let reach: Float = 0.12
    private static let height: Float = 0.11
    private static let rise: Duration = .milliseconds(900)
    private static let fall: Duration = .milliseconds(2200)
    private static let step: Duration = .milliseconds(33)

    let entity = Entity()
    private var level: Float = 0
    private var easing: Task<Void, Never>?

    init() {
        entity.name = Self.name
        var light = PointLightComponent(color: Self.colour, intensity: 0, attenuationRadius: Self.radius)
        light.attenuationFalloffExponent = 2
        entity.components.set(light)
        entity.isEnabled = false
    }

    /// Where the light stands for the piece as `layout` places it, in the decor stage's space; nil when it is stored.
    static func spot(of piece: String, in layout: DecorLayout) -> SIMD3<Float>? {
        guard let placement = layout.placement(of: piece) else { return nil }
        let middle = SIMD2<Float>(Float(DecorGrid.metres(placement.u)), Float(DecorGrid.metres(placement.v)))
        let towardRoom = simd_length(middle) > 0.01 ? -simd_normalize(middle) : SIMD2<Float>(0, 0)
        let at = middle + towardRoom * reach
        return [at.x, DecorStage.floorY + height, at.y]
    }

    func show(_ light: PlayLight, steady: Bool) {
        let target: Float =
            switch light {
            case .off: 0
            case .quiet: steady ? Self.steady : Self.quiet
            case .firstLook: steady ? Self.steady : Self.raised
            }
        easing?.cancel()
        if steady || light == .off && !entity.isEnabled {
            set(target)
            return
        }
        let over = target > level ? Self.rise : Self.fall
        easing = Task { [weak self] in await self?.ease(to: target, over: over) }
    }

    private func ease(to target: Float, over: Duration) async {
        let start = level
        let steps = max(1, Int(over / Self.step))
        for index in 1...steps {
            try? await Task.sleep(for: Self.step)
            if Task.isCancelled { return }
            let t = Float(index) / Float(steps)
            let eased = t * t * (3 - 2 * t)
            set(start + (target - start) * eased)
        }
    }

    private func set(_ intensity: Float) {
        level = intensity
        entity.isEnabled = intensity > 0
        guard var light = entity.components[PointLightComponent.self] else { return }
        light.intensity = intensity
        entity.components.set(light)
    }
}
