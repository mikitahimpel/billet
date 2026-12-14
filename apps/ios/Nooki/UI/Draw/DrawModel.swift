import Design
import FeatureCanvas
import Foundation
import Ink
import MomentsInterface
import Observation
import ProfileInterface
import ShopInterface
import WidgetInterface
import WidgetUI
import QuartzCore
import SwiftUI
import Transport
import UsInterface
import Wire

@MainActor
@Observable
final class DrawModel {
    enum Tool { case pen, eraser }

    enum SendState: Equatable { case idle, sending, failed }

    /// Marker width as a fraction of the canvas width: about 12 points on a 390-point phone.
    static let penWidth = 0.032
    /// How close to a stroke the eraser has to pass, as a fraction of the canvas width.
    static let eraserReach = 0.04

    var tool = Tool.pen
    var ink = PaletteInk.free
    var wallpaper = riddleWallpaper
    static let riddleWallpaper = LockWallpaper.blush
    var photo: UIImage?
    private(set) var sendState = SendState.idle

    /// This phone's finished strokes, oldest first, under their live ids. Every change goes to the partner.
    private var mine: [LiveStroke] = [] {
        didSet { room?.canvasChanged(mine) }
    }
    private(set) var current: Stroke?
    /// Earlier versions of `mine`. Snapshots rather than single strokes, so undo also brings back what the
    /// eraser or a clear took.
    private var undoStack: [[LiveStroke]] = []
    private var erasing = false

    private var batcher = LiveStrokeBatcher()
    private var ticker: Task<Void, Never>?

    /// The pair's room socket; nil without a server or a partner, and then the canvas is this phone's alone.
    let room: LiveRoom?
    let partner: PartnerWords

    init(room: LiveRoom?, partner: PartnerWords) {
        self.room = room
        self.partner = partner
        room?.onClear = { [weak self] in self?.wipe() }
    }

    // MARK: What is on the canvas

    var partnerStrokes: [Stroke] {
        guard let room else { return [] }
        return room.state.strokes + room.state.openStrokes.keys.sorted().compactMap { room.state.openStrokes[$0] }
    }

    /// Everything on the canvas, as it is sent.
    var drawing: [Stroke] { (room?.state.strokes ?? []) + strokes }

    /// This phone's finished strokes, oldest first.
    var strokes: [Stroke] { mine.map(\.stroke) }

    var isPartnerDrawing: Bool { room?.state.partner == .drawing }
    var isEmpty: Bool { drawing.isEmpty }
    var canUndo: Bool { current == nil && !undoStack.isEmpty }

    // MARK: Lifecycle

    func appeared() {
        room?.connect()
        room?.setDrawing(true)
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                self?.tick()
            }
        }
    }

    func disappeared() {
        finishStroke()
        ticker?.cancel()
        room?.setDrawing(false)
        room?.disconnect()
    }

    #if DEBUG
    func loadLandingDemo() {
        mine = LandingDemo.drawing().enumerated().map { LiveStroke(id: Int(Int32.max) - $0.offset, stroke: $0.element) }
    }
    #endif

    // MARK: Drawing

    /// The finger at `point` (unit-square coordinates) while it is down.
    func touch(_ point: Point) {
        switch tool {
        case .pen: draw(point)
        case .eraser: erase(at: point)
        }
    }

    func lift() {
        erasing = false
        finishStroke()
    }

    private func draw(_ point: Point) {
        let now = CACurrentMediaTime()
        guard let stroke = current else {
            current = Stroke(color: PaletteInk.wire(ink.dark), width: Self.penWidth, points: [point])
            send(batcher.begin(color: PaletteInk.wire(ink.dark), width: Self.penWidth, at: point, time: now))
            return
        }
        current = Stroke(color: stroke.color, width: stroke.width, points: stroke.points + [point])
        send(batcher.add(point, time: now))
    }

    private func finishStroke() {
        guard let stroke = current, let id = batcher.openID else { return }
        current = nil
        send(batcher.end())
        undoStack.append(mine)
        mine.append(LiveStroke(id: id, stroke: stroke))
    }

    /// Takes away this phone's strokes that the eraser passes over; the partner's are theirs to erase.
    private func erase(at point: Point) {
        let reach = Self.eraserReach
        let kept = mine.filter { live in
            !live.stroke.points.contains { hypot($0.x - point.x, $0.y - point.y) < reach + live.stroke.width / 2 }
        }
        guard kept.count != mine.count else { return }
        if !erasing { undoStack.append(mine) }
        erasing = true
        mine = kept
    }

    func undo() {
        guard canUndo, let previous = undoStack.popLast() else { return }
        mine = previous
    }

    /// Wipes the canvas for both partners. Undo brings this phone's strokes back.
    func clear() {
        finishStroke()
        guard !isEmpty else { return }
        room?.sendLive(.clear)
        wipe()
    }

    private func wipe() {
        current = nil
        guard !mine.isEmpty else { return }
        undoStack.append(mine)
        mine = []
    }

    private func tick() {
        send(batcher.tick(time: CACurrentMediaTime()))
    }

    private func send(_ frames: [ClientMessage]) {
        for frame in frames { room?.sendLive(frame) }
    }

    // MARK: Sending

    /// Pins the drawing to the board as a doodle that waits, marked unsent, until `TextNoteSync` delivers it under
    /// the note's own id, so a retry never sends it twice; and keeps it in Moments. Without a server it only goes to
    /// Moments.
    func send(api: APIClient?, canvas: CGSize, state: HomeState) async -> Bool {
        await send { drawing in
            if api != nil {
                guard Self.queue(drawing, canvas: canvas, paper: wallpaper.paper, journal: state.journal) else {
                    return false
                }
            }
            if let keepsake = DrawingImage.keepsake(drawing, canvas: canvas, wallpaper: wallpaper, photo: photo) {
                state.journal.addMoment(keepsake, caption: "For \(partner.subject)")
            }
            return true
        }
    }

    /// False when the drawing could not be drawn or stored.
    static func queue(_ drawing: [Stroke], canvas: CGSize, paper: PaperColor, journal: Journal) -> Bool {
        guard let png = DrawingImage.png(drawing, canvas: canvas), let picture = UIImage(data: png),
            let compact = try? InkEncoder.encodeKeepingWhatFits(drawing)
        else { return false }
        return journal.addNote(doodle: picture, compact: compact, paper: Note.Paper(paper))
    }

    /// Hands the finished drawing to `deliver`, which says whether it went, and keeps `sendState` while it runs. A
    /// note and a Draw & guess riddle go out through it.
    func send(_ deliver: ([Stroke]) async -> Bool) async -> Bool {
        finishStroke()
        let drawing = self.drawing
        guard !drawing.isEmpty, sendState != .sending else { return false }
        sendState = .sending
        let sent = await deliver(drawing)
        sendState = sent ? .idle : .failed
        return sent
    }

    /// The drawing as it is sent: its PNG for /v1/media and its compact strokes.
    static func encoded(_ drawing: [Stroke], canvas: CGSize) throws -> (png: Data, compact: CompactStrokes) {
        guard let png = DrawingImage.png(drawing, canvas: canvas) else { throw InkError.encodingFailed }
        return (png, try InkEncoder.encodeWithinBudget(drawing))
    }
}

private extension Note.Paper {
    init(_ paper: PaperColor) {
        switch paper {
        case .butter: self = .butter
        case .blush: self = .blush
        case .sage: self = .sage
        case .sky: self = .sky
        case .cream: self = .cream
        }
    }
}

@MainActor
enum DrawingImage {
    /// The ink alone on a clear background, the canvas's shape: what widgets and history lay on their wallpaper.
    static func png(_ strokes: [Stroke], canvas: CGSize) -> Data? {
        let renderer = ImageRenderer(content: InkLayer(strokes: strokes).frame(width: canvas.width, height: canvas.height))
        renderer.scale = 2
        return renderer.uiImage?.pngData()
    }

    static func keepsake(_ strokes: [Stroke], canvas: CGSize, wallpaper: LockWallpaper, photo: UIImage?) -> UIImage? {
        let content = ZStack {
            LockWallpaperView(wallpaper: wallpaper, photo: photo)
            InkLayer(strokes: strokes)
        }
        .frame(width: canvas.width, height: canvas.height)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        return renderer.uiImage
    }
}
