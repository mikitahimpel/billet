import DecorInterface
import MischiefInterface
import Pet
import RoomInterface

/// What the room tells the shell about the toy mouse game, the mouse it draws, and the cat watching.
extension RoomController {
    /// The Bedroom's pieces a mouse can be hidden by. A piece put away in the closet offers no spot.
    static let bedroomSpots: [(piece: String, spot: MischiefSpot)] = [
        ("base-bedroom-bed", .bed), ("base-bedroom-nightstand", .nightstand), ("base-bedroom-dresser", .dresser),
        ("base-bedroom-catbed", .bedroomCatBed), ("base-bedroom-rug", .rug), ("base-bedroom-bowls", .bowls),
        ("base-bedroom-slippers", .slippers), ("base-bedroom-books", .books),
    ]
    /// The Bedroom's floor above the pivot (`CityRoomScene.catPlan`).
    static let bedroomFloor = 0.014

    /// The spots of both rooms, told when they change.
    func tellMischiefSpots() {
        var points = knownBedroomPoints(decor.layout)
        if let home { points.merge(Self.livingPoints(home)) { living, _ in living } }
        let map = MischiefSpotMap(points)
        guard map != spotsTold else { return }
        spotsTold = map
        emit.yield(.spotsKnown(map))
        placeMouse()
    }

    /// The cat's own spots in the Living room, where she stands at each.
    private static func livingPoints(_ home: DioramaScene) -> [MischiefSpot: MischiefSpotMap.Point] {
        var points: [MischiefSpot: MischiefSpotMap.Point] = [:]
        for (spot, destination) in home.catSpots {
            guard let spot = MischiefSpot(rawValue: spot.rawValue), let at = destination.path.last?.at else { continue }
            points[spot] = .init(x: Double(at.x), y: Double(at.y), z: Double(at.z))
        }
        let beside = home.bedCenter + bedSide
        points[.home] = .init(x: Double(beside.x), y: Double(beside.y), z: Double(beside.z))
        return points
    }

    /// From the bed's middle to the floor beside it, clear of the bed (0.36 wide) after `ToyMouse.inset`.
    private static let bedSide: SIMD3<Float> = [0.3, 0, 0.04]

    /// `bedroomPoints` for the layout, worked out again only when the layout changes: the status refresh asks
    /// every second, and finding free floor beside a piece builds the room's occupancy twice.
    private func knownBedroomPoints(_ layout: DecorLayout) -> [MischiefSpot: MischiefSpotMap.Point] {
        if let known = bedroomPointsKnown, known.layout == layout { return known.points }
        let points = Self.bedroomPoints(layout)
        bedroomPointsKnown = (layout, points)
        return points
    }

    /// The free floor beside each of the Bedroom's pieces that stands in it.
    static func bedroomPoints(_ layout: DecorLayout) -> [MischiefSpot: MischiefSpotMap.Point] {
        var points: [MischiefSpot: MischiefSpotMap.Point] = [:]
        for (piece, spot) in bedroomSpots {
            guard let placement = layout.placement(of: piece), placement.space == .bedroom else { continue }
            let centre = (x: DecorGrid.metres(placement.u), z: DecorGrid.metres(placement.v))
            let floor = layout.standing(near: centre, beside: piece, in: .bedroom) ?? centre
            points[spot] = .init(x: floor.x, y: bedroomFloor, z: floor.z)
        }
        return points
    }

    func showMouse(_ mouse: MischiefMouse?) {
        guard mouse != mouseShown else { return }
        mouseShown = mouse
        placeMouse()
    }

    /// Stands the mouse in the room its spot is in, once that room is built and the spot is known.
    func placeMouse() {
        guard let mouse = mouseShown, let point = spotsTold.points[mouse.spot] else {
            toyMouse.show(nil, at: .zero, in: nil)
            return
        }
        let room: CatRoom? = switch mouse.spot.room {
        case .living: home
        case .bedroom: city
        }
        toyMouse.show(mouse.pose, at: [Float(point.x), Float(point.y), Float(point.z)], in: room)
    }

    func mischief(_ cue: MischiefCue) { current?.director?.mischief(cue) }
}
