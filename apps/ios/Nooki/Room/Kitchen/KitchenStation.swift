import FeatureKitchen
import KitchenInterface
import RealityKit
import UIKit

/// One step of a recipe played in the kitchen corner: it builds its props under the stage's root, answers touches,
/// and hands back how the step went once, from `update`. The cook stage plays them one after another.
@MainActor
protocol KitchenStation: AnyObject {
    /// In the pivot's space.
    var focus: [SIMD3<Float>] { get }
    /// Half the width the station is framed at, at least, round its focus; and how far the camera rises over it.
    var framing: (pad: Float, rise: Float) { get }
    var cue: GameCue? { get }
    var action: String? { get }
    var assist: String? { get }
    func began(_ touch: GameTouch)
    func moved(_ touch: GameTouch)
    func ended(_ touch: GameTouch?)
    /// The step's result, the one frame it ends.
    func update(_ dt: Float) -> StepResult?
    func act()
    func assistAct()
    func remove()
}

extension KitchenStation {
    /// Wide enough that the island round a station shows, which tells where on the counter it is.
    var framing: (pad: Float, rise: Float) { (0.12, 0) }
    var action: String? { nil }
    var assist: String? { nil }
    func moved(_ touch: GameTouch) {}
    func ended(_ touch: GameTouch?) {}
    func act() {}
    func assistAct() {}
}

/// What every station is built with: where to put its props, the tray and the hand's feel.
@MainActor
struct StationKit {
    let parent: Entity
    let deck: GameDeck
    let feel: KitchenHaptics

    /// One of the kitchen's own fixed pieces (an appliance, the pan on the hob), found by name from the stage's root.
    func fixture(_ name: String) -> Entity? {
        var top = parent
        while let up = top.parent { top = up }
        return top.findEntity(named: CookingKitchen.fixtureName(name))
    }
}

/// Where the kitchen's stations stand, in the pivot's space.
enum KitchenPlaces {
    static var islandTop: Float { CookingKitchen.lift([0, CookingKitchenLayout.islandTop, 0]).y }
    static var board: SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.board.point([0, KitchenSizes.boardTop, 0]))
    }
    /// The hob's right ring, the one the static pan leaves free.
    static var ring: SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.hob.point(KitchenSizes.hobRings[1]))
    }
    static func appliance(_ appliance: Appliance) -> SIMD3<Float> {
        CookingKitchen.lift(CookingKitchenLayout.spot(appliance).point(.zero))
    }
}

/// Circles drawn anywhere on the screen, any size: the turning of the finger's path, not its angle round a point, so
/// a circle beside the bowl or a small one off to the side counts as fully as one traced round the rim. The tool's
/// place on its circle follows the way the finger heads.
struct Circling {
    /// The shortest time a pace is read over, so two reads in one instant do not divide by nothing.
    private static let shortest: TimeInterval = 1.0 / 120
    /// Points the finger must travel before its heading is read again: shorter steps are mostly jitter.
    private static let step: CGFloat = 6
    /// The sharpest turn one step may count, so a jab back and forth is not taken for circles.
    private static let sharpest: Double = .pi / 2
    let center: SIMD3<Float>
    private var anchor: CGPoint?
    private var heading: Double?
    /// Which way the last turn went on the screen: 1 clockwise, -1 the other way.
    private var sense: Double = 1
    /// Turns swept since the pace was last read, and when that was.
    private var unread = 0.0
    private var readAt = ProcessInfo.processInfo.systemUptime

    init(center: SIMD3<Float>) { self.center = center }

    /// Turns swept since the last touch, either way.
    mutating func turns(_ touch: GameTouch) -> Double {
        guard let anchor else {
            anchor = touch.point
            return 0
        }
        let dx = touch.point.x - anchor.x
        let dy = touch.point.y - anchor.y
        guard hypot(dx, dy) >= Self.step else { return 0 }
        self.anchor = touch.point
        let now = atan2(Double(dy), Double(dx))
        defer { heading = now }
        guard let heading else { return 0 }
        var delta = now - heading
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        guard abs(delta) <= Self.sharpest else { return 0 }
        if delta != 0 { sense = delta > 0 ? 1 : -1 }
        let turns = abs(delta) / (2 * .pi)
        unread += turns
        return turns
    }

    /// Turns a second since the last read, by the clock: frames and touches do not arrive evenly, and a frame's own
    /// time is capped, so neither can be trusted to measure the finger.
    mutating func pace() -> Double {
        let now = ProcessInfo.processInfo.systemUptime
        let pace = unread / max(now - readAt, Self.shortest)
        unread = 0
        readAt = now
        return pace
    }

    mutating func lift() {
        anchor = nil
        heading = nil
    }

    /// Where on its circle the tool is, round `center` on the counter (x right, z toward the player, as the screen's
    /// x and y): a quarter turn behind the way the finger heads, on the side the circle curves toward.
    var angle: Float? {
        heading.map { Float($0 - sense * .pi / 2) }
    }
}

/// What every station takes for a tap: a touch that moves less than `tapSlop` points and lifts within `tapTime`.
enum KitchenGesture {
    static let tapSlop: CGFloat = 12
    static let tapTime: TimeInterval = 0.35

    /// Whether a touch that went down at `start` and lifts at `end` now was a tap.
    static func isTap(from start: CGPoint, at time: TimeInterval, to end: CGPoint) -> Bool {
        let moved = hypot(end.x - start.x, end.y - start.y)
        return moved < tapSlop && ProcessInfo.processInfo.systemUptime - time < tapTime
    }
}

// MARK: - Chop

/// Chop: the knife hangs over the food and follows the finger across it, settling onto the uncut line nearest the
/// finger; a swipe down, or a tap, brings it through the food there (`ChopMachine`). Anywhere on the food is a
/// target. Each cut parts the food at that line, and a piece cut free on both sides tips over onto its cut face. The
/// dashed guides show where the lines are, and the one the knife is on is lit.
@MainActor
final class ChopStation: KitchenStation {
    /// Points the finger moves down the screen to bring the knife through.
    private static let swipe: CGFloat = 30
    /// The knife's edge above the food's top while it aims: high enough to read as over the food rather than through it.
    private static let hover: Float = 0.036
    /// How far the cut parts move apart at a cut, each way: a gap that shows from the camera, so each cut reads.
    private static let part: Float = 0.01
    /// The blade's middle along the knife model's length and the blade's length, in metres: the blade is the model's
    /// -x end (`KitchenFinish`).
    private static let bladeMiddle: Float = -0.045
    private static let bladeLength: Float = 0.085
    private static let guideOff: UInt32 = 0x5B3A28
    private static let guideOn: UInt32 = 0xF2C94C

    private let kit: StationKit
    private let root: Entity
    private let food: Food
    private var state = ChopMachine.start(pieces: FoodLook.pieceCount)
    private let whole: Entity
    private let cutGroup: Entity
    private let pieces: [Entity]
    private let knife: Entity
    /// Soft contact shadows on the board: one under the blade, following it, and one under each piece once it shows.
    private let bladeShade: Entity
    private var pieceShades: [Entity] = []
    private var knifeX: Spring<SIMD2<Float>>
    private var knifeY: Spring<SIMD2<Float>>
    private var guides: [[ModelEntity]] = []
    private var flights: [Flight] = []
    private var fallen: Set<Int> = []
    private var cutLines: Set<Int> = []
    private var lit: Set<Int> = []
    private var stroke: (point: CGPoint, at: TimeInterval)?
    private var struck = false
    private var strikeHold: Float = 0
    private var jiggle = Spring<SIMD2<Float>>(scalar: 0, stiffness: 500, damping: 9)
    private var result: StepResult?
    private var reported = false
    private var touched = false
    private let center = KitchenPlaces.board
    /// The food's span along x and its top, in the root's space; the cut boundaries between its pieces.
    private let span: ClosedRange<Float>
    private let top: Float
    private let boundaries: [Float]

    init(food: Food, kit: StationKit) {
        self.food = food
        self.kit = kit
        root = kit.parent.group()
        whole = FoodLook.make(food, .raw)
        whole.position = center
        root.addChild(whole)
        cutGroup = root.group(at: center)
        pieces = FoodLook.pieces(food)
        for piece in pieces {
            cutGroup.addChild(piece)
            piece.isEnabled = false
        }
        let bounds = whole.visualBounds(relativeTo: root)
        span = bounds.min.x...max(bounds.max.x, bounds.min.x + 0.01)
        top = bounds.max.y
        let space = root
        boundaries = pieces.dropLast().map { $0.visualBounds(relativeTo: space).max.x }
        let knifeModel = KitchenArt.part(.tool(.knife), "knife")
        // Blade across the food with the handle toward the player and turned a little to the right, so the edge comes
        // down across the food's x and the blade still shows from the front.
        // The blade's middle, not its heel, over the line: the handle then lies clear of the food, toward the player.
        knifeModel.orientation = simd_quatf(angle: -1.15, axis: [0, 1, 0])
        knifeModel.position = [0.015, 0, 0.065]
        // Over the first line from the start, where the hand shows the first cut.
        let ready = boundaries.first ?? center.x
        knife = root.group(at: [ready, top + Self.hover, center.z])
        knife.addChild(knifeModel)
        // On the board's face, where the food stands, lying along the blade as the knife above it lies.
        let face = bounds.min.y
        bladeShade = root.group(at: [ready, face, center.z])
        let lying = bladeShade.group(at: [knifeModel.position.x, 0, knifeModel.position.z],
                                     rotation: knifeModel.orientation)
        lying.contactBlob(at: [Self.bladeMiddle, 0, 0], width: Self.bladeLength, depth: 0.016)
        for piece in pieces {
            let size = piece.visualBounds(relativeTo: root).extents
            let shade = root.group(at: [piece.position(relativeTo: root).x, face, center.z])
            shade.contactBlob(at: .zero, width: max(size.x, size.y) * 1.2, depth: size.z * 1.1)
            shade.isEnabled = false
            pieceShades.append(shade)
        }
        knifeX = Spring(scalar: ready, stiffness: 380, damping: 30)
        knifeY = Spring(scalar: top + Self.hover, stiffness: 900, damping: 34)
        for x in boundaries {
            let dashes = (-1...1).map { i in
                root.box(0.0016, 0.0012, 0.006, r: 0.0005, Clay.matte(Self.guideOff, roughness: 0.9),
                         at: [x, top + 0.003, center.z + Float(i) * 0.011])
            }
            guides.append(dashes)
        }
        kit.deck.say("Swipe down or tap on the \(food.title.lowercased()) to cut")
    }

    /// The food and the knife close, the board running past the frame at its ends: the board is the surface they lie
    /// on, and the food is the game.
    var focus: [SIMD3<Float>] {
        [center + [-0.06, 0, 0.02], center + [0.06, 0, 0.02], center + [0, 0.04, 0]]
    }

    /// Close and steeply from above: the knife, the slices parting and the pieces landing are the game, and they are
    /// small. Steeper, the wall cabinets leave the frame and the board fills it.
    var framing: (pad: Float, rise: Float) { (0.015, 1.1) }

    /// On the next line to cut, again whenever the player waits (`GameCoach`).
    var cue: GameCue? {
        guard result == nil, let line = nextLine else { return nil }
        let x = boundaries[line]
        let z = center.z + 0.02
        return GameCue(step: 10, gesture: .drag(to: [x, center.y, z]), at: [x, top + 0.05, z])
    }

    /// The uncut line the knife would take: the one nearest the knife, or the first, before any touch.
    private var nextLine: Int? {
        guard case .chopping(let board) = state else { return nil }
        guard touched else { return board.nearestOpen(to: 0) }
        return board.nearestOpen(to: machineAt(knifeX.goal))
    }

    /// Where along the machine's 0...1 a point across the food falls: each cut boundary is the machine's line, and
    /// between them the scale is stretched, so a cut on a boundary scores full and one between scores by the gap.
    private func machineAt(_ x: Float) -> Double {
        guard case .chopping(let board) = state else { return 0 }
        let xs = [span.lowerBound] + boundaries + [span.upperBound]
        let ts = [0.0] + board.lines + [1.0]
        guard x > xs[0] else { return 0 }
        for i in 1..<xs.count where x <= xs[i] {
            let k = Double((x - xs[i - 1]) / max(xs[i] - xs[i - 1], 1e-4))
            return ts[i - 1] + (ts[i] - ts[i - 1]) * k
        }
        return 1
    }

    func began(_ touch: GameTouch) {
        touched = true
        stroke = (touch.point, ProcessInfo.processInfo.systemUptime)
        struck = false
        aim(touch)
    }

    func moved(_ touch: GameTouch) {
        guard let stroke else { return }
        if !struck, touch.point.y - stroke.point.y > Self.swipe { strike() }
        if !struck { aim(touch) }
    }

    func ended(_ touch: GameTouch?) {
        defer { stroke = nil }
        guard let stroke, let touch, !struck else { return }
        if KitchenGesture.isTap(from: stroke.point, at: stroke.at, to: touch.point) { strike() }
    }

    /// The knife goes over the finger and settles on the uncut line nearest it, so a cut anywhere on the food lands
    /// on a line; off the food it follows the finger freely.
    private func aim(_ touch: GameTouch) {
        guard let point = touch.onPlane(y: top) else { return }
        let x = min(max(point.x, span.lowerBound - 0.015), span.upperBound + 0.015)
        knifeX.goal = snapped(x) ?? x
    }

    private func snapped(_ x: Float) -> Float? {
        guard span.contains(x), case .chopping(let board) = state else { return nil }
        guard let line = board.nearestOpen(to: machineAt(x)) else { return nil }
        return boundaries[line]
    }

    private func strike() {
        struck = true
        knifeY.goal = center.y + 0.001
        strikeHold = 0.14
        // Where the knife is going, not where its spring has reached: a quick tap cuts on the line it settles on.
        let (next, outputs) = ChopMachine.transition(state, .cut(at: machineAt(knifeX.goal)))
        state = next
        for output in outputs {
            switch output {
            case .cut(let line, let score):
                kit.feel.cut(clean: score >= 80)
                jiggle.velocity.x = -4
                cut(line)
                if score >= 90 { kit.deck.cheer() }
            case .missed:
                kit.feel.thump()
                jiggle.velocity.x = 6
                kit.deck.say("Cut on the food itself", for: 2)
            case .finished(let done):
                result = done
                tipOver(all: true)
            }
        }
    }

    /// The food parts at `line`: the first cut opens it into its pieces and knocks the stalk off.
    private func cut(_ line: Int) {
        if cutLines.isEmpty {
            whole.isEnabled = false
            for piece in pieces { piece.isEnabled = true }
            if let stalk = whole.children.first(where: { $0.name.hasSuffix("_top") }) {
                let loose = stalk.clone(recursive: true)
                loose.transform = Transform(matrix: stalk.transformMatrix(relativeTo: root))
                root.addChild(loose)
                var landing = loose.transform
                landing.translation += [0.05, -(top - center.y) * 0.7, 0.03]
                landing.rotation = simd_quatf(angle: 1.2, axis: [0, 0, 1]) * landing.rotation
                flights.append(Flight(loose, to: landing, duration: 0.5, height: 0.03))
            }
        }
        cutLines.insert(line)
        for dash in guides[line] { dash.isEnabled = false }
        for (i, piece) in pieces.enumerated() where !fallen.contains(i) {
            piece.position.x += i <= line ? -Self.part : Self.part
        }
        tipOver(all: false)
    }

    /// Lays each piece cut free on both sides (or every piece, at the end) down on its cut face.
    private func tipOver(all: Bool) {
        for (i, piece) in pieces.enumerated() where !fallen.contains(i) {
            let free = (i == 0 || cutLines.contains(i - 1)) && (i == pieces.count - 1 || cutLines.contains(i))
            guard all || free else { continue }
            fallen.insert(i)
            piece.isEnabled = true
            whole.isEnabled = false
            let rest = Fall.rest(of: piece, index: i, count: pieces.count)
            flights.append(Flight(piece, to: rest, duration: 0.5 + 0.06 * Float(i % 2), height: 0.022))
        }
    }

    func update(_ dt: Float) -> StepResult? {
        if strikeHold > 0 {
            strikeHold -= dt
            if strikeHold <= 0 { knifeY.goal = top + Self.hover }
        }
        knifeX.step(dt)
        knifeY.step(dt)
        knife.position = [knifeX.x, knifeY.x, center.z]
        bladeShade.position.x = knifeX.x
        for (piece, shade) in zip(pieces, pieceShades) {
            shade.isEnabled = piece.isEnabled
            let at = piece.visualBounds(relativeTo: root).center
            shade.position.x = at.x
            shade.position.z = at.z
        }
        jiggle.step(dt)
        let squash = 1 + jiggle.x * 0.02
        whole.scale = [1 / squash, squash, 1 / squash]
        cutGroup.scale = [1 / squash, squash, 1 / squash]
        flights = flights.compactMap { flight in
            var flight = flight
            guard flight.step(dt) else { return flight }
            kit.feel.land(0.4)
            return nil
        }
        lightGuides()
        if case .chopping(let board) = state {
            let left = board.lines.count - board.cuts.count
            // The food's name with the count: a new food starts again from 0 %, and the label says why. Short, so it
            // fits beside the meter on an SE.
            let label = "\(food.title) · \(left)"
            kit.deck.show(Double(board.cuts.count) / Double(board.lines.count), label)
        }
        guard let result, !reported, flights.isEmpty, !holds else { return nil }
        reported = true
        return result
    }

    /// Set by `-kitchen.stage` (Debug builds): the step keeps its finished board on screen instead of moving on.
    private var holds = false

    #if DEBUG
    /// Cuts the first `count` lines as a player's taps would, for `-kitchen.stage`; a finished board then holds.
    func cutForScreenshot(_ count: Int) {
        holds = true
        for line in boundaries.indices.prefix(count) {
            knifeX.goal = boundaries[line]
            strike()
            struck = false
        }
    }
    #endif

    /// The next line's dashes are honey: the one the knife is on, or the first before any touch.
    private func lightGuides() {
        let next = nextLine
        for (line, dashes) in guides.enumerated() where !cutLines.contains(line) {
            let near = line == next
            // Only on a change: a new material every frame starves the renderer.
            guard near != lit.contains(line) else { continue }
            if near { lit.insert(line) } else { lit.remove(line) }
            for dash in dashes {
                dash.model?.materials = [Clay.matte(near ? Self.guideOn : Self.guideOff, roughness: 0.9)]
            }
        }
    }

    func remove() { root.removeFromParent() }
}

// MARK: - Whisk and stir

/// Whisk in a bowl on the board, or stir a pot on the hob (`PaceMachine`): circles drawn round the middle. The whisk
/// or the spoon trails the finger on a spring. Whisking breaks the lumps one by one, each with a tick; too fast
/// throws drips. Stirring starts once the cut food has been dragged from the board into the pot; the pot bubbles and
/// rumbles more as it heats.
@MainActor
final class PaceStation: KitchenStation {
    /// The circle the tool's tip draws, round the middle.
    private static let reach: Float = 0.018
    /// How many lumps the batter has: a tick for each as it goes.
    private static let lumps = 8
    private let kit: StationKit
    private let root: Entity
    private let kind: PaceMachine.Kind
    private let foods: [Food]
    private var state: PaceMachine.State
    private var circling: Circling
    private let tool: Entity
    private var tip: Spring<SIMD3<Float>>
    private var lumpy: Entity?
    private var contents: Entity
    private var soup: ModelEntity?
    private var soupShown: UInt32 = 0
    private let puffs: Puffs
    private var waiting: [(food: Food, model: Entity, home: SIMD3<Float>)] = []
    private var dragging: Int?
    /// Where the touch that may be a tap went down: a tap anywhere drops the nearest waiting food into the pot.
    private var press: (point: CGPoint, at: TimeInterval)?
    private var dropping: [Flight] = []
    private var swept = 0.0
    private var broken = 0
    private var clock: Float = 0
    private var result: StepResult?
    private var reported = false

    init(kind: PaceMachine.Kind, foods: [Food], kit: StationKit) {
        self.kind = kind
        self.foods = foods
        self.kit = kit
        state = PaceMachine.start(kind)
        root = kit.parent.group()
        puffs = Puffs(under: root)
        let center: SIMD3<Float>
        switch kind {
        case .whisk:
            center = KitchenPlaces.board
            root.group(at: center).addChild(KitchenArt.part(.tool(.bowl), "bowl"))
            let food = foods.first ?? .batter
            contents = root.group(at: center)
            if food == .batter {
                contents.addChild(KitchenArt.part(.food(.batter), "smooth"))
                let lumps = KitchenArt.part(.food(.batter), "lumpy")
                lumps.position.y = 0.0004
                contents.addChild(lumps)
                lumpy = lumps
            } else {
                let ball = FoodLook.make(food, .raw)
                ball.scale = .init(repeating: 0.7)
                ball.position.y = 0.006
                contents.addChild(ball)
            }
            tool = root.group(at: center)
            tool.addChild(KitchenArt.part(.tool(.whisk), "whisk"))
            kit.deck.say("Draw circles anywhere, steady")
        case .stir:
            center = KitchenPlaces.ring + [0, 0.012, 0]
            root.group(at: center).addChild(KitchenArt.part(.tool(.pot), "pot"))
            let lid = root.group(at: center + [0.09, -0.01, 0.05], rotation: simd_quatf(angle: 0.3, axis: [1, 0, 0]))
            lid.addChild(KitchenArt.part(.tool(.pot), "lid"))
            lid.position.y -= KitchenSizes.potHeight
            let surface = root.cylinder(0.002, KitchenSizes.potRadius * 0.9, Clay.matte(0xE58A5C, roughness: 0.25),
                                        at: center + [0, KitchenSizes.potHeight * 0.62, 0])
            soup = surface
            contents = root.group(at: center + [0, KitchenSizes.potHeight * 0.62, 0])
            tool = root.group(at: center)
            let spoon = KitchenArt.part(.tool(.spoon), "spoon")
            spoon.orientation = simd_quatf(angle: 1.3, axis: [1, 0, 0])
            tool.addChild(spoon)
            // The cut food waits on the island's free strip in front of the pot, to be tapped or dragged in: beside
            // it, on the left, stands the hob's other ring with the pan, and the food would look as if frying.
            for (i, food) in foods.enumerated() {
                let home = center + [-0.07 + Float(i) * 0.05, -0.012, 0.075]
                let model = FoodLook.make(food, .chopped)
                model.scale = .init(repeating: 0.55)
                model.position = home
                root.addChild(model)
                waiting.append((food, model, home))
            }
            kit.deck.say(waiting.isEmpty ? "Draw circles anywhere to stir" : "Tap the food to drop it in the pot")
        }
        tip = Spring(center + [Self.reach, 0, 0], stiffness: 140, damping: 14)
        circling = Circling(center: center)
    }

    private var center: SIMD3<Float> { circling.center }

    /// Stirring waits until everything is in the pot.
    private var cooking: Bool { waiting.isEmpty && dropping.isEmpty }

    var focus: [SIMD3<Float>] {
        // The stir's frame reaches forward to the food waiting in front of the pot.
        let front: Float = kind == .stir ? 0.1 : 0.04
        return [center + [-0.08, 0, front], center + [0.07, 0, front], center + [0, 0.11, 0]]
    }

    /// Close and steep over the pot or bowl and the food in front of it, as the chop is framed: the default margin
    /// left the food tiny and cut the appliances behind at the frame's edges.
    var framing: (pad: Float, rise: Float) { (0.02, 0.9) }

    /// Shown again whenever the player waits (`GameCoach`).
    var cue: GameCue? {
        if let first = waiting.first { return GameCue(step: 21, gesture: .tap, at: first.home) }
        guard result == nil else { return nil }
        return GameCue(step: 20, gesture: .drag(to: center + [0.03, 0, 0.03]), at: center + [-0.03, 0, -0.01])
    }

    func began(_ touch: GameTouch) {
        if !waiting.isEmpty {
            press = (touch.point, ProcessInfo.processInfo.systemUptime)
            let nearest = waiting.indices.min {
                touch.distance(to: waiting[$0].home) < touch.distance(to: waiting[$1].home)
            }
            if let nearest, touch.distance(to: waiting[nearest].home) < 0.06 { dragging = nearest }
            return
        }
        circling.lift()
        _ = circling.turns(touch)
    }

    func moved(_ touch: GameTouch) {
        if let dragging {
            if let point = touch.onPlane(y: KitchenPlaces.islandTop + 0.03) { waiting[dragging].model.position = point }
            return
        }
        guard cooking else { return }
        let turns = circling.turns(touch)
        swept += turns
        // A light tick each quarter turn: the tool scraping round.
        if swept > 0.25 {
            swept = 0
            kit.feel.tick(0.25)
        }
    }

    func ended(_ touch: GameTouch?) {
        circling.lift()
        let tapped = isTap(touch)
        press = nil
        guard let index = dragging ?? (tapped && !waiting.isEmpty ? 0 : nil) else { return }
        dragging = nil
        let part = waiting[index]
        let flat = SIMD2(part.model.position.x - center.x, part.model.position.z - center.z)
        guard tapped || simd_length(flat) < KitchenSizes.potRadius * 1.6 else {
            let home = Transform(scale: part.model.scale, translation: part.home)
            dropping.append(Flight(part.model, to: home, duration: 0.3))
            return
        }
        waiting.remove(at: index)
        var into = part.model.transform
        into.translation = center + [0, KitchenSizes.potHeight * 0.6, 0]
        into.scale = .init(repeating: 0.4)
        dropping.append(Flight(part.model, to: into, duration: 0.35, height: 0.03))
        kit.feel.tick(0.6)
        if waiting.isEmpty { kit.deck.say("Draw circles anywhere to stir") }
    }

    private func isTap(_ touch: GameTouch?) -> Bool {
        guard let press, let touch else { return false }
        return KitchenGesture.isTap(from: press.point, at: press.at, to: touch.point)
    }

    func update(_ dt: Float) -> StepResult? {
        clock += dt
        puffs.update(dt)
        let wasDropping = dropping.count
        dropping = dropping.compactMap { flight in
            var flight = flight
            return flight.step(dt) ? nil : flight
        }
        if dropping.count < wasDropping, kind == .stir {
            kit.feel.land(0.5)
            puffs.splash(at: center + [0, KitchenSizes.potHeight * 0.65, 0], color: 0xE58A5C, count: 6, speed: 0.06)
        }
        if cooking { play(dt) }
        moveTool(dt)
        guard let result, !reported else { return nil }
        reported = true
        kit.feel.stop()
        return result
    }

    private func play(_ dt: Float) {
        // The frame's share of the steady pace, so the machine reads the same pace whatever the frame rate.
        state = PaceMachine.transition(state, .turned(circling.pace() * Double(dt))).0
        let (next, outputs) = PaceMachine.transition(state, .tick(Double(dt)))
        state = next
        for output in outputs {
            switch output {
            case .splashed:
                kit.feel.thump()
                let rim = kind == .whisk ? KitchenSizes.bowlHeight : KitchenSizes.potHeight
                puffs.splash(at: center + [0, rim, 0], color: kind == .whisk ? 0xF4E2B0 : 0xD9533A, count: 8)
                kit.deck.say("Easy! A little slower", for: 2)
            case .finished(let done):
                result = done
                lumpy?.isEnabled = false
                if done.burnt {
                    soup?.model?.materials = [Clay.matte(0x5A2A1E, roughness: 0.4)]
                    kit.deck.say("It caught on the bottom", for: 3)
                }
            }
        }
        guard case .going(let bowl) = state else { return }
        show(bowl)
    }

    private func show(_ bowl: PaceMachine.Bowl) {
        let label: String
        if kind == .stir, bowl.heat > 0.75 {
            label = "Too hot, stir!"
        } else {
            label = bowl.inBand ? "Just right" : (bowl.pace < 0.9 ? "Faster" : "Slower")
        }
        kit.deck.show(bowl.progress, label)
        switch kind {
        case .whisk:
            let now = Int(bowl.progress * Double(Self.lumps))
            if now > broken {
                broken = now
                kit.feel.tick(0.6)
            }
            lumpy?.kitchenOpacity(Float(max(1 - bowl.progress * 1.2, 0)))
            contents.orientation = simd_quatf(angle: clock * Float(bowl.pace) * 1.5, axis: [0, 1, 0])
        case .stir:
            let heat = Float(bowl.heat)
            let tone = Self.soupTone(progress: Float(bowl.progress), heat: heat)
            if tone != soupShown {
                soupShown = tone
                soup?.model?.materials = [Clay.matte(tone, roughness: 0.25)]
            }
            kit.feel.hum(heat * 0.45, sharpness: 0.15)
            let bubbles = heat * 6
            if Float.random(in: 0...1) < bubbles * (1.0 / 60) {
                let a = Float.random(in: 0...(2 * .pi))
                let r = Float.random(in: 0...(KitchenSizes.potRadius * 0.7))
                let at = center + [cos(a) * r, KitchenSizes.potHeight * 0.64, sin(a) * r]
                puffs.rise(at: at, color: 0xF2A27A, size: 0.002)
            }
            if heat > 0.6, Float.random(in: 0...1) < 0.08 {
                puffs.rise(at: center + [0, KitchenSizes.potHeight + 0.01, 0], color: 0xFFFFFF, size: 0.007)
            }
            for (i, child) in contents.children.enumerated() {
                child.position.y = sin(clock * 3 + Float(i)) * 0.0015
            }
        }
    }

    /// The soup reddens as it comes together and darkens toward a burn.
    private static func soupTone(progress: Float, heat: Float) -> UInt32 {
        let thin = SIMD3<Float>(0xE5, 0x8A, 0x5C)
        let rich = SIMD3<Float>(0xD0, 0x43, 0x2E)
        let dark = SIMD3<Float>(0x6A, 0x2E, 0x22)
        var c = thin + (rich - thin) * min(progress, 1)
        c += (dark - c) * max((heat - 0.75) / 0.25, 0)
        return (UInt32(c.x) << 16) | (UInt32(c.y) << 8) | UInt32(c.z)
    }

    private func moveTool(_ dt: Float) {
        if let angle = circling.angle {
            tip.target = center + [cos(angle) * Self.reach, 0, sin(angle) * Self.reach]
        }
        tip.step(dt)
        tool.position = tip.value + [0, kind == .whisk ? 0.004 : KitchenSizes.potHeight * 0.45, 0]
        // The tool leans into the way it moves.
        let lean = SIMD2(tip.velocity.x, tip.velocity.z) * 2.5
        let axis = simd_normalize(SIMD3<Float>(lean.y, 1e-5, -lean.x))
        tool.orientation = simd_quatf(angle: min(simd_length(lean), 0.35), axis: axis)
    }

    func remove() {
        kit.feel.stop()
        root.removeFromParent()
    }
}
