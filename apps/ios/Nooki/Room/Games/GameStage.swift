import FeatureGames
import GamesInterface
import MomentsInterface
import WidgetInterface
import WidgetUI
import RealityKit
import SwiftUI
import UIKit
import UsInterface
import Design

/// One finger on the game: where it is on screen, and its ray into the room's pivot space.
struct GameTouch {
    let point: CGPoint
    let origin: SIMD3<Float>
    let direction: SIMD3<Float>

    /// Where the ray meets the level plane at height `y`, or nil when it runs away from it.
    func onPlane(y: Float) -> SIMD3<Float>? {
        guard abs(direction.y) > 1e-4 else { return nil }
        let t = (y - origin.y) / direction.y
        return t > 0 ? origin + direction * t : nil
    }

    func distance(to p: SIMD3<Float>) -> Float {
        let v = p - origin
        return simd_length(v - direction * max(simd_dot(v, direction), 0))
    }
}

/// The gesture a game teaches now, on the thing to touch: the hand shows it there until the first touch.
struct GameCue: Equatable {
    enum Gesture: Equatable {
        case tap, hold, rub
        /// From `at` to here, in the pivot's space.
        case drag(to: SIMD3<Float>)
    }

    /// Which step of the game it teaches; a new step shows the hand again.
    let step: Int
    let gesture: Gesture
    /// In the pivot's space.
    let at: SIMD3<Float>
}

/// A game played in the room: it builds its props under `root`, answers touches and moves on each frame, telling
/// the controller what to show through `deck`.
@MainActor
protocol GameStage: AnyObject {
    /// In the pivot's space.
    var focus: [SIMD3<Float>] { get }
    func began(_ touch: GameTouch)
    func moved(_ touch: GameTouch)
    func ended(_ touch: GameTouch?)
    func update(_ dt: Float)
    /// The overlay's button (Feed, Serve), if the game has one now.
    var action: String? { get }
    /// A second, quieter button beside it (Clean up) for a touch action done without the finger, if there is one now.
    var assist: String? { get }
    /// What to show the player now, or nil when the game needs no gesture.
    var cue: GameCue? { get }
    /// Where she glances from her head, in points on screen, instead of at the player; nil for the usual gaze.
    var glance: CGSize? { get }
    /// 0...1: how far the camera leans in toward the game's center, for a game that has a moment to look at.
    var push: Float { get }
    /// 0...1: how far the camera rises toward looking straight down, for a game played on a tabletop whose moves
    /// read best from above (the kitchen's knife).
    var rise: Float { get }
    /// Where she sits for this game, in the pivot's space, so she can be put back if she is ever off screen.
    var seat: SIMD3<Float>? { get }
    func act()
    func assistAct()
    /// Gives the room back: props gone, the cat on her way home.
    func tearDown()
}

extension GameStage {
    var action: String? { nil }
    var assist: String? { nil }
    func assistAct() {}
    var cue: GameCue? { nil }
    var glance: CGSize? { nil }
    var push: Float { 0 }
    var rise: Float { 0 }
    var seat: SIMD3<Float>? { nil }
    func act() {}
}

/// The progress tray's content: what is filling, how full, and the count in words where there is one.
struct GameMeter: Equatable {
    let value: Double
    let label: String
    let detail: String?
}

/// A setting the player slides in the tray, such as the mixer's speed: where the finger set it, what the machine
/// really runs at (a wander can push it off), and the range that is right. All in 0...1.
struct GameDial: Equatable {
    let label: String
    let value: Double
    let actual: Double
    let band: ClosedRange<Double>
    let notches: Int
}

/// What a game shows over the room and the feel of it in the hand.
@MainActor
@Observable
final class GameDeck {
    /// The Settings switch: the tuned taps below play only while it is on.
    @ObservationIgnored let haptics: Haptics

    init(haptics: Haptics) { self.haptics = haptics }

    var hint: String?
    /// Hidden with nil.
    var bar: GameMeter?
    var result: GameResult?
    /// Hidden with nil.
    var dial: GameDial?
    /// Where the player slid the dial to, 0...1; the stage that shows the dial answers it.
    @ObservationIgnored var dialMoved: (Double) -> Void = { _ in }

    /// Sets `bar` when it has moved by a percent, reached an end or changed its label: a stage reports it every
    /// frame, and each write re-renders the bar.
    func show(_ value: Double, _ label: String, detail: String? = nil) {
        if let bar, bar.label == label, bar.detail == detail, abs(bar.value - value) < 0.01, value > 0, value < 1 { return }
        bar = GameMeter(value: value, label: label, detail: detail)
    }
    /// Sets `dial` when it has moved by a percent: a stage reports it every frame, and each write re-renders the tray.
    func show(_ new: GameDial) {
        if let dial, dial.label == new.label, abs(dial.value - new.value) < 0.01, abs(dial.actual - new.actual) < 0.01 {
            return
        }
        dial = new
    }

    /// Where a point in the pivot's space shows on screen, and how many points a meter there spans.
    @ObservationIgnored var project: (SIMD3<Float>) -> CGPoint? = { _ in nil }
    @ObservationIgnored var pointsPerMeter: (SIMD3<Float>) -> CGFloat = { _ in 1 }
    @ObservationIgnored private var hintAge: Float = 0
    @ObservationIgnored private var hintFor: Float = .infinity
    @ObservationIgnored private let light = UIImpactFeedbackGenerator(style: .light)
    @ObservationIgnored private let soft = UIImpactFeedbackGenerator(style: .soft)
    @ObservationIgnored private let firm = UIImpactFeedbackGenerator(style: .medium)

    /// Shows `text`, for `seconds` or until replaced.
    func say(_ text: String?, for seconds: Float = .infinity) {
        hint = text
        hintAge = 0
        hintFor = seconds
    }

    func tick(_ dt: Float) {
        hintAge += dt
        if hintAge > hintFor { hint = nil; hintFor = .infinity }
    }

    /// Something went well, for her to squint happily at the player; `big` for the game's end.
    @ObservationIgnored private(set) var cheers: [Bool] = []

    func cheer(big: Bool = false) { cheers.append(big) }

    func takeCheers() -> [Bool] {
        defer { cheers.removeAll() }
        return cheers
    }

    // A game's touch is tuned to the finger (a brush stroke is softer than a tap), so these keep their own
    // impacts instead of `Haptic`'s five; they still follow the switch.
    func tap(_ intensity: CGFloat = 0.6) {
        guard haptics.isEnabled else { return }
        light.impactOccurred(intensity: intensity)
    }

    func stroke() {
        guard haptics.isEnabled else { return }
        soft.impactOccurred(intensity: 0.5)
    }

    func thump() {
        guard haptics.isEnabled else { return }
        firm.impactOccurred()
    }
}

/// Where each room has the games played: a patch of open floor near the camera, the cat's seat there, and how big
/// she is. In the pivot's space, y the floor's top.
struct GameSpots {
    let center: SIMD3<Float>
    let floor: Float
    /// Open floor in front of the camera, where the laser's lesson is shown.
    let area: FloorArea
    /// Where the laser dot may go: the whole floor of a room, the mat of a corner.
    let reach: FloorArea
    /// Meters.
    let length: Float
    /// Across the screen from left to right, and toward the camera, along the floor at the room's home view.
    let right: SIMD3<Float>
    let toward: SIMD3<Float>

    init(room: CatRoom) {
        let direction = room.framing.direction
        toward = simd_normalize(SIMD3(direction.x, 0, direction.z))
        right = simd_normalize(simd_cross([0, 1, 0], toward))
        if room is TabletopRoom {
            floor = TabletopRoom.floorTop
            center = [0, floor, 0.02]
            area = FloorArea(x: -0.25...0.25, z: -0.15...0.3)
            reach = area
            length = 0.22
        } else if room is CityRoomScene {
            floor = 0.014
            center = [0.02, floor, 0.16]
            area = FloorArea(x: -0.3...0.25, z: -0.05...0.38)
            reach = .room
            length = 0.2
        } else {
            floor = 0.023
            center = [0.3, floor, 0.12]
            area = FloorArea(x: 0.05...0.55, z: -0.2...0.36)
            reach = .room
            length = 0.22
        }
    }

    /// `x` across the screen and `z` toward the camera from the center, on the floor.
    func at(_ x: Float, _ z: Float, up y: Float = 0) -> SIMD3<Float> {
        center + right * x + toward * z + [0, y, 0]
    }

    /// The yaw that has her face the player, a little turned so she is not flat on.
    var facingPlayer: Float { Self.yaw(from: .zero, to: toward) - 0.3 }

    /// The yaw that faces her from `from` toward `to` (0 faces -z).
    static func yaw(from: SIMD3<Float>, to: SIMD3<Float>) -> Float {
        atan2(-(to.x - from.x), -(to.z - from.z))
    }
}

extension CatRoom {
    /// Sends Mochi to `spot` facing `facing` and sitting there; `play` adds a couple of paw pats as she lands.
    func send(to spot: SIMD3<Float>, facing yaw: Float, id: String, play: Bool = false, arrive: (() -> Void)? = nil) {
        walker?.go(to: CatWalker.Destination(
            id: id, path: [.init(at: spot, move: .jump)], rest: yaw, play: play, arrive: arrive))
    }
}

extension CatRoom {
    /// She backs off from a mess with a shake, and comes back with a slow blink once it is gone.
    func react(toMess messy: Bool, seat: SIMD3<Float>, back: SIMD3<Float>, facing: Float, id: String) {
        send(to: messy ? back : seat, facing: facing, id: id)
        walker?.behavior.perform(messy ? .shake : .slowBlink)
    }
}

extension Entity {
    private static let blobTexture: TextureResource? = {
        let size = CGSize(width: 128, height: 128)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(white: 0, alpha: 0.4).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else {
                return
            }
            context.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0,
                                                 endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        }
        return image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }()

    /// A soft contact shadow on the floor under a prop: a baked blob, no light and no shadow map.
    func contactBlob(at position: SIMD3<Float>, width: Float, depth: Float, lift: Float = 0.0015) {
        guard let texture = Self.blobTexture else { return }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        let blob = ModelEntity(mesh: .generatePlane(width: width, depth: depth), materials: [material])
        blob.position = position + [0, lift, 0]
        addChild(blob)
    }
}
