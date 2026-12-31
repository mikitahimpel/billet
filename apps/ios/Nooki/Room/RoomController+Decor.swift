import DecorInterface
import Pet
import RealityKit
import RoomInterface
import SwiftUI

/// The pieces the player stands in the Home room: what is drawn, what the cat avoids, and where a finger
/// puts a piece. The arrangement itself lives with the shell; the room draws what it is told.
extension RoomController {
    func showDecor(_ next: RoomDecor) {
        let before = Set(decor.layout.placements.map(\.item))
        decor = next
        guard let home else { return }
        decorStage.apply(next, receiver: home.iblReceiver)
        if home.iblReceiver == nil, decorRetries < 6 {
            decorRetries += 1
            Task {
                try? await Task.sleep(for: .seconds(1))
                showDecor(decor)
            }
        }
        let occupancy = next.layout.occupancy()
        if occupancy != home.avoid { home.avoid = occupancy }
        noticeNewPiece(in: next, before: before, home: home)
        var cut: Set<NookiSpot> = []
        for (name, spot) in [("ball", NookiSpot.ball), ("basket", .basket), ("sill", .sill)]
        where !next.layout.canVisit(name) { cut.insert(spot) }
        if cut != home.cutOff { home.cutOff = cut }
        let places = Self.cat(places: next.layout)
        // A piece that only moved keeps its spot's name: the way to it is what changed.
        let moved = places.contains { spot, place in
            guard let old = home.placedSpots[spot] else { return true }
            return old.id != place.id || old.path.map(\.at) != place.path.map(\.at) || old.rest != place.rest
        }
        if moved || places.count != home.placedSpots.count { home.placedSpots = places }
        home.arrange(next.layout)
        city?.arrange(next)
        playPieceMoved()
        #if DEBUG || LABS_YES
        perfDecorChanged()
        #endif
    }

    /// A piece newly stood on the floor: once the player is done arranging, she goes over and sniffs it.
    private func noticeNewPiece(in next: RoomDecor, before: Set<String>, home: CatRoom) {
        let firstLook = !decorShown
        decorShown = true
        let added = next.layout.placements.first { $0.surface == .floor && !before.contains($0.item) }
        if !firstLook, let added { decorNew = added.item }
        guard !next.isArranging, let item = decorNew else { return }
        decorNew = nil
        guard let piece = next.layout.placement(of: item) else { return }
        let at = (DecorGrid.metres(piece.u), DecorGrid.metres(piece.v))
        guard let stop = next.layout.occupancy().nearestFree(to: at) else { return }
        let floor: Float = 0.023
        let spawn = next.layout.bedTakeoff()
        let path: [CatWalker.Waypoint] = [
            .init(at: [Float(spawn.x), floor, Float(spawn.z)], move: .jump),
            .init(at: [Float(stop.x), floor, Float(stop.z)], move: .walk),
        ]
        let yaw = Float(atan2(-(at.0 - stop.x), -(at.1 - stop.z)))
        home.director?.sniffNew(CatWalker.Destination(id: "sniff.\(item)", path: path, rest: yaw, sniff: true))
    }

    /// Where the cat goes to use each kind of piece the player stood: down from her bed, to the floor beside the
    /// piece by whatever way the floor leaves her when she sets off, then up onto a seat.
    private static func cat(places layout: DecorLayout) -> [NookiSpot: CatWalker.Destination] {
        let floor: Float = 0.023
        let spawn = layout.bedTakeoff()
        var spots: [NookiSpot: CatWalker.Destination] = [:]
        for plan in layout.catSpots() {
            func waypoint(_ point: Occupancy.Point, _ move: CatWalker.Waypoint.Move) -> CatWalker.Waypoint {
                .init(at: [Float(point.x), floor, Float(point.z)], move: move)
            }
            var path = [waypoint(spawn, .jump), waypoint(plan.approach, .walk)]
            var yaw = Float.pi * 0.75
            if let top = plan.top {
                path.append(.init(at: [Float(top.point.x), 0.014 + Float(top.height), Float(top.point.z)], move: .jump))
                if let heading = plan.heading { yaw = Float(heading) }
            } else if let item = DecorItem.item(shopID: plan.item), let placement = layout.placement(of: item.id) {
                let dx = DecorGrid.metres(placement.u) - plan.approach.x
                let dz = DecorGrid.metres(placement.v) - plan.approach.z
                yaw = Float(atan2(-dx, -dz))
            }
            let spot: NookiSpot =
                switch plan.use {
                case .sofa: .sofa
                case .windowSeat: .windowSeat
                case .post: .post
                case .catBed: .catBed
                case .crate: .crate
                }
            // On a seat she rests in the piece itself: where it is a bed, her tail lies over its rim.
            spots[spot] = CatWalker.Destination(
                id: "placed.\(plan.use.rawValue)", path: path, rest: yaw, bed: plan.top == nil ? nil : plan.item)
        }
        return spots
    }

    // MARK: Touch

    /// The room on screen and the stage that draws its pieces: a touch arranges those.
    private var arranged: (room: CatRoom, stage: DecorStage)? {
        switch shown {
        case .city:
            guard let city else { return nil }
            return (city, city.decorStage)
        case .home, .board:
            guard let home else { return nil }
            return (home, decorStage)
        }
    }

    private func world(_ point: CGPoint, onto plane: simd_float4x4) -> SIMD3<Float>? {
        guard let room = arranged?.room, let unproject = room.unprojector, let hit = unproject(point, plane) else {
            return nil
        }
        return room.pivot.convert(position: hit, from: nil)
    }

    private enum Plane {
        case floor, back, left

        func matrix(_ pivot: Entity, lifted: Float = 0) -> simd_float4x4 {
            let base = pivot.transformMatrix(relativeTo: nil)
            switch self {
            case .floor:
                return base * Self.translation([0, DecorStage.floorY + lifted, 0])
            case .back:
                return base * Self.translation([0, 0, -0.5]) * simd_float4x4(simd_quatf.x(.pi / 2))
            case .left:
                return base * Self.translation([-0.5, 0, 0]) * simd_float4x4(simd_quatf.z(-.pi / 2))
            }
        }

        private static func translation(_ t: SIMD3<Float>) -> simd_float4x4 {
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4(t, 1)
            return m
        }
    }

    private func hit(_ point: CGPoint, _ plane: Plane, lifted: Float = 0) -> SIMD3<Float>? {
        guard let room = arranged?.room else { return nil }
        return world(point, onto: plane.matrix(room.pivot, lifted: lifted))
    }

    /// The piece under the screen point, a wall piece first.
    func decorPiece(at point: CGPoint) -> String? {
        guard let stage = arranged?.stage else { return nil }
        if let back = hit(point, .back), let id = stage.wallPiece(at: back, on: .backWall) { return id }
        if let left = hit(point, .left), let id = stage.wallPiece(at: left, on: .leftWall) { return id }
        return stage.floorPiece { hit(point, .floor, lifted: $0) }
    }

    /// How many cells the piece's middle is from where the finger first touched, so it does not jump.
    func decorGrab(_ item: String, at point: CGPoint) -> (du: Int, dv: Int) {
        guard let placement = decor.layout.placement(of: item) else { return (0, 0) }
        switch placement.surface {
        case .floor:
            guard let p = hit(point, .floor) else { return (0, 0) }
            return (placement.u - DecorGrid.cell(Double(p.x)), placement.v - DecorGrid.cell(Double(p.z)))
        case .backWall:
            guard let p = hit(point, .back) else { return (0, 0) }
            return (placement.u - DecorGrid.cell(Double(p.x)), 0)
        case .leftWall:
            guard let p = hit(point, .left) else { return (0, 0) }
            return (placement.u - DecorGrid.cell(Double(p.z)), 0)
        }
    }

    /// Where the finger puts `item`, snapped to the grid; a wall piece may cross to the other wall.
    func decorSpot(for item: String, at point: CGPoint, grab: (du: Int, dv: Int)) -> Placement? {
        guard let placement = decor.layout.placement(of: item) else { return nil }
        let limit = Occupancy.reach
        func clamped(_ cell: Int) -> Int { min(max(cell, -limit), limit) }
        switch placement.surface {
        case .floor:
            guard let p = hit(point, .floor) else { return nil }
            return placement.moved(
                to: .floor, u: clamped(DecorGrid.cell(Double(p.x)) + grab.du),
                v: clamped(DecorGrid.cell(Double(p.z)) + grab.dv))
        case .backWall, .leftWall:
            let back = hit(point, .back).flatMap { $0.x >= -0.49 && $0.x <= 0.49 && $0.y > 0.05 && $0.y < 0.8 ? $0 : nil }
            let left = hit(point, .left).flatMap { $0.z >= -0.49 && $0.z <= 0.49 && $0.y > 0.05 && $0.y < 0.8 ? $0 : nil }
            let onBack = placement.surface == .backWall
            if let back, onBack || left == nil {
                return placement.moved(to: .backWall, u: clamped(DecorGrid.cell(Double(back.x)) + grab.du), v: 0)
            }
            if let left {
                return placement.moved(to: .leftWall, u: clamped(DecorGrid.cell(Double(left.z)) + grab.du), v: 0)
            }
            return nil
        }
    }
}

/// Over the room while the pieces are arranged: a touch on a piece chooses it, a drag moves it, and the
/// room itself does not turn.
struct DecorTouchLayer: View {
    let controller: RoomController

    private struct Touch {
        let item: String?
        var dragging = false
        var grab = (du: 0, dv: 0)
        var last: Placement?
    }

    @State private var touch: Touch?

    var body: some View {
        Color.clear
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        var current = touch ?? Touch(item: controller.decorPiece(at: value.startLocation))
                        defer { touch = current }
                        guard let item = current.item else { return }
                        let moved = hypot(value.translation.width, value.translation.height)
                        guard current.dragging || moved > 8 else { return }
                        if !current.dragging {
                            current.dragging = true
                            current.grab = controller.decorGrab(item, at: value.startLocation)
                            controller.decorTouched(.dragBegan(item))
                        }
                        guard let spot = controller.decorSpot(for: item, at: value.location, grab: current.grab),
                            spot != current.last
                        else { return }
                        current.last = spot
                        controller.decorTouched(.dragged(spot))
                    }
                    .onEnded { _ in
                        defer { touch = nil }
                        guard let touch else { return }
                        if touch.dragging {
                            controller.decorTouched(.dropped)
                        } else if let item = touch.item {
                            controller.decorTouched(.tapped(item))
                        } else {
                            controller.decorTouched(.tappedEmpty)
                        }
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Room")
            .accessibilityIdentifier("decorTouchLayer")
            .accessibilityAddTraits(.allowsDirectInteraction)
            .ignoresSafeArea()
    }
}
