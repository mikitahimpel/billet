import Design
import FeaturePuzzles
import SwiftUI

/// The cat's shelf from the front: the door square at the bottom, the nook at the top, each thing
/// in its owner's colour with its picture, and the squares the cat can reach from the door softly
/// lit, so the two see the way up open and close as they pack. A tap is reported as a square.
struct ShelfBoardCanvas: View {
    let board: ShelfBoard
    let isMine: (ShelfPiece) -> Bool
    /// A piece the cat points at, drawn as a dashed outline where it goes.
    var hint: Int?
    var climbing = false
    let tap: (ShelfCell) -> Void

    @State private var width: CGFloat = 0

    static let mine = Color.honey
    static let theirs = Color.lilac
    private static let reachOpacity = 0.22

    var body: some View {
        let level = board.level
        Canvas { context, size in
            let cell = size.width / CGFloat(level.width)
            draw(&context, size: size, cell: cell)
        }
        .aspectRatio(CGFloat(level.width) / CGFloat(level.height), contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(.rect)
        .gesture(
            SpatialTapGesture().onEnded { value in
                guard width > 0 else { return }
                let cell = width / CGFloat(level.width)
                let at = ShelfCell(x: Int(value.location.x / cell), y: Int(value.location.y / cell))
                guard level.contains(at) else { return }
                tap(at)
            }
        )
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement()
        .accessibilityLabel("The shelf")
        .accessibilityValue(board.hasWayUp ? "There is a way up" : "The way up is closed")
    }

    private func rect(_ at: ShelfCell, _ cell: CGFloat) -> CGRect {
        CGRect(x: CGFloat(at.x) * cell, y: CGFloat(at.y) * cell, width: cell, height: cell)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, cell: CGFloat) {
        let level = board.level
        let corner = CGSize(width: Space.xs, height: Space.xs)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.well))
        let reach = board.reach
        for y in 0..<level.height {
            for x in 0..<level.width {
                let at = ShelfCell(x: x, y: y)
                let square = rect(at, cell).insetBy(dx: Space.xxs, dy: Space.xxs)
                if reach.contains(at) {
                    context.fill(Path(roundedRect: square, cornerSize: corner),
                                 with: .color(Color.honey.opacity(Self.reachOpacity)))
                }
                context.stroke(Path(roundedRect: square, cornerSize: corner), with: .color(Ink.separator),
                               lineWidth: 1)
            }
        }
        drawShelves(&context, size: size, cell: cell)
        drawPieces(&context, cell: cell, corner: corner)
        mark(&context, "door.left.hand.open", at: level.door, cell: cell)
        mark(&context, "moon.zzz.fill", at: level.nook, cell: cell)
        if climbing { drawClimb(&context, cell: cell) }
        if let hint, let piece = level.piece(hint), let spot = level.solution[hint] {
            var outline = Path()
            for at in board.cells(of: piece, spot) {
                outline.addRoundedRect(in: rect(at, cell).insetBy(dx: Space.xs, dy: Space.xs), cornerSize: corner)
            }
            context.stroke(outline, with: .color(Color.honeyDeep),
                           style: StrokeStyle(lineWidth: 2, dash: [Space.xs, Space.xs]))
        }
    }

    /// A plank under every other row: it is a shelf, after all.
    private func drawShelves(_ context: inout GraphicsContext, size: CGSize, cell: CGFloat) {
        var planks = Path()
        for row in stride(from: 2, to: board.level.height, by: 2) {
            let y = CGFloat(row) * cell
            planks.move(to: CGPoint(x: 0, y: y))
            planks.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(planks, with: .color(Ink.textTertiary), lineWidth: 2)
    }

    private func drawPieces(_ context: inout GraphicsContext, cell: CGFloat, corner: CGSize) {
        for piece in board.level.pieces {
            guard let placement = board.placed[piece.id] else { continue }
            let cells = board.cells(of: piece, placement)
            var path = Path()
            for at in cells {
                path.addRoundedRect(in: rect(at, cell).insetBy(dx: 1, dy: 1), cornerSize: corner)
            }
            let tint = isMine(piece) ? Self.mine : Self.theirs
            context.fill(path, with: .color(tint))
            if let middle = Self.middle(of: cells) {
                let glyph = Text(Image(systemName: piece.thing.symbol)).font(.ourioHeadline)
                    .foregroundStyle(Ink.heroInk)
                context.draw(glyph, at: CGPoint(x: rect(middle, cell).midX, y: rect(middle, cell).midY))
            }
        }
    }

    private func mark(_ context: inout GraphicsContext, _ symbol: String, at: ShelfCell, cell: CGFloat) {
        let glyph = Text(Image(systemName: symbol)).font(.ourioHeadline).foregroundStyle(Color.honeyDeep)
        context.draw(glyph, at: CGPoint(x: rect(at, cell).midX, y: rect(at, cell).midY))
    }

    /// Paw prints up the way the cat takes.
    private func drawClimb(_ context: inout GraphicsContext, cell: CGFloat) {
        for at in board.climb.dropFirst().dropLast() {
            let paw = Text(Image(systemName: "pawprint.fill")).font(.ourioCaption).foregroundStyle(Color.honeyDeep)
            context.draw(paw, at: CGPoint(x: rect(at, cell).midX, y: rect(at, cell).midY))
        }
    }

    /// The square of a thing nearest its centre, where its picture goes.
    static func middle(of cells: [ShelfCell]) -> ShelfCell? {
        guard !cells.isEmpty else { return nil }
        let x = Double(cells.map(\.x).reduce(0, +)) / Double(cells.count)
        let y = Double(cells.map(\.y).reduce(0, +)) / Double(cells.count)
        return cells.min { a, b in
            hypot(Double(a.x) - x, Double(a.y) - y) < hypot(Double(b.x) - x, Double(b.y) - y)
        }
    }
}

/// One thing's outline, small, turned as it is held, filling a square `side` wide.
struct ShelfShapeGlyph: View {
    let shape: ShelfShape
    let tint: Color
    var side = Size.cardMark

    /// The gap between two squares of the shape, as a share of a square.
    private static let gap = 0.12

    var body: some View {
        Canvas { context, size in
            let span = CGFloat(max(shape.width, shape.height, 1))
            let cell = min(size.width, size.height) / span
            let left = (size.width - CGFloat(shape.width) * cell) / 2
            let top = (size.height - CGFloat(shape.height) * cell) / 2
            let inset = cell * Self.gap / 2
            var path = Path()
            for at in shape.cells {
                path.addRect(CGRect(x: left + CGFloat(at.x) * cell, y: top + CGFloat(at.y) * cell,
                                    width: cell, height: cell).insetBy(dx: inset, dy: inset))
            }
            context.fill(path, with: .color(tint))
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

extension ShelfThing {
    var symbol: String {
        switch self {
        case .yarn: "circle.dotted.circle"
        case .mug: "cup.and.saucer.fill"
        case .plant: "leaf.fill"
        case .books: "books.vertical.fill"
        case .lamp: "lamp.table.fill"
        case .box: "shippingbox.fill"
        case .frame: "photo.artframe"
        case .radio: "radio.fill"
        case .camera: "camera.fill"
        case .gift: "gift.fill"
        case .teddy: "teddybear.fill"
        case .guitar: "guitars.fill"
        case .records: "opticaldisc.fill"
        case .cushion: "square.stack.fill"
        }
    }

    var title: String {
        switch self {
        case .yarn: "Yarn ball"
        case .mug: "Mugs"
        case .plant: "Plant"
        case .books: "Books"
        case .lamp: "Lamp"
        case .box: "Box"
        case .frame: "Photo frame"
        case .radio: "Radio"
        case .camera: "Camera"
        case .gift: "Gift"
        case .teddy: "Teddy"
        case .guitar: "Guitar"
        case .records: "Records"
        case .cushion: "Cushions"
        }
    }
}
