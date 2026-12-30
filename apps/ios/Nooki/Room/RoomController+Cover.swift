import BilletKit
import QuartzCore
import RoomInterface
import UIKit

/// The cover over the room (`RoomCoverMachine`): the stage tells it when the room leaves the screen and comes back,
/// and it lifts once the room has drawn whole. docs/scene-loading.md has the cases and the measurements.
extension RoomController {
    /// Frames the room draws at its full size before it counts as on screen. A `RealityView` grown back from a point
    /// ticks before its first frame reaches the screen; a few frames more cover that.
    static let settleFrames = 8
    /// How often the room's pixels are read while the cover waits: a read is a few milliseconds of the main thread.
    static let pixelReadInterval: CFTimeInterval = 0.1

    static func makeCover(initial: RoomCoverMachine.State) -> Store<RoomCoverMachine> {
        Store(initial: initial, changed: { state in
            SceneTrace.event("cover", "\(state)")
        }) { output in
            switch output {
            case .wait(let id):
                try? await Task.sleep(for: RoomCoverMachine.longestWait)
                return .waited(id)
            case .lift(let id):
                try? await Task.sleep(for: .seconds(RoomCoverTiming.fade))
                return .faded(id)
            }
        }
    }

    /// While the cover stands with no picture, the room is held invisible on the backdrop until it fades in.
    var hidesRoom: Bool { cover.state.stand == .backdrop && !cover.state.isLifting }

    /// The room is about to leave the screen or be replaced. A room on screen whole is kept as the cover's picture.
    func coverLeft() {
        guard !isStandIn else { return }
        var pictured = false
        if case .live = cover.state, let snapshot = pixels.snapshot() {
            picture = .screen(snapshot, of: coverTarget)
            pictured = true
        }
        cover.send(.left(pictured: pictured))
    }

    /// `scene` can be seen again, or is in the place of the room before it: the cover waits until it has drawn.
    func coverShown(_ scene: RoomScene) {
        guard !isStandIn else { return }
        coverTarget = scene
        settleFrom = nil
        if case .screen(_, let pictured)? = picture, Self.isBoard(pictured) != Self.isBoard(scene) {
            picture = nil
            cover.send(.pictureElsewhere)
        }
        cover.send(.shown)
        guard case .waiting(_, let wait) = cover.state else { return }
        watch(wait)
    }

    /// The board is the Moments tab's room and the others the World's. The picture is the window's, bars included, so
    /// one tab's picture over the other's room would show that tab's header under the live one.
    private static func isBoard(_ scene: RoomScene) -> Bool {
        switch scene {
        case .board: true
        case .home, .city: false
        }
    }

    /// The room's view has its full size, or is a point while no room can be seen (`RoomViewSize`).
    func coverSized(_ full: Bool) {
        roomSized = full
        if !full { settleFrom = nil }
    }

    /// Checks on every screen refresh until the room has drawn whole, or the cover has moved on.
    private func watch(_ wait: Int) {
        var lastRead: CFTimeInterval = 0
        Task { [weak self] in
            await ScreenFrames.until(timeout: RoomCoverMachine.longestWait) { [weak self] in
                guard let self, self.isWaiting(on: wait) else { return true }
                let now = CACurrentMediaTime()
                let reads = now - lastRead >= Self.pixelReadInterval
                if reads { lastRead = now }
                return self.hasDrawnWhole(readingPixels: reads)
            }
            guard let self, self.isWaiting(on: wait), self.hasDrawnWhole(readingPixels: true) else { return }
            SceneTrace.event("cover drew", "\(self.coverTarget)")
            self.cover.send(.drew)
            self.emit.yield(.drew(self.coverTarget))
        }
    }

    private func isWaiting(on wait: Int) -> Bool {
        guard case .waiting(_, let current) = cover.state else { return false }
        return current == wait
    }

    /// The room waited on is built, finished and driven, and its frames reach the screen.
    private func hasDrawnWhole(readingPixels: Bool) -> Bool {
        guard isBuilt(coverTarget), shown == coverTarget, let room = current else { return false }
        if let home = room as? DioramaScene, !home.isReady { return false }
        if readingPixels, pixels.showsRoom() { return true }
        guard roomSized else { return false }
        let drawn = loop?.framesDrawn ?? 0
        guard let start = settleFrom, start.room == ObjectIdentifier(room) else {
            settleFrom = (ObjectIdentifier(room), room.frame, drawn)
            return false
        }
        // Its own loop counts frames handed to the screen; a `RealityView` only the room's own ticks.
        if loop != nil { return drawn - start.drawn >= Self.settleFrames }
        return room.frame - start.frame >= Self.settleFrames
    }

    private func isBuilt(_ scene: RoomScene) -> Bool {
        switch scene {
        case .home: home != nil
        case .city: city != nil
        case .board: board != nil
        }
    }

    /// Drops the picture once the cover has gone, so it holds no memory while the room is live.
    func coverFaded() {
        guard case .live = cover.state else { return }
        picture = nil
    }
}
