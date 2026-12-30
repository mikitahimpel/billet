import Design
import FeaturePuzzles
import SwiftUI

/// The checkers board, this phone's side at the bottom: flat squares in two warm tones, men as
/// discs in the pair's two colours with a crown for a king, the last turn's squares washed, the
/// picked piece ringed with dots where it may go. A tap is reported as a square, 0 to 63 in reading
/// order from dark's far left corner whichever way the board is turned.
struct CheckersBoardCanvas: View {
    let play: CheckersMachine.Play
    /// The square the first move goes through next, ringed until it is played.
    var cue: Int?
    let tap: (Int) -> Void

    @State private var width: CGFloat = 0

    static let mine = Color.honey
    static let theirs = Color.lilac
    /// The dark squares, light enough that a lilac man on them keeps its edge.
    private static let darkSquareOpacity = 0.26
    private static let lastTurnOpacity = 0.32
    /// A man fills this share of its square, leaving a gap to the next.
    private static let pieceScale: CGFloat = 0.78
    /// The groove on a man's face, as a share of its radius.
    private static let grooveScale: CGFloat = 0.62
    private static let targetScale: CGFloat = 0.18
    private static let ringWidth: CGFloat = 2.5

    private var size: Int { CheckersBoard.size }
    /// Light is drawn turned round, so each phone's own men start at the bottom.
    private var turned: Bool { play.mine == .light }

    var body: some View {
        Canvas { context, canvas in
            let cell = canvas.width / CGFloat(size)
            drawSquares(&context, cell: cell)
            drawRings(&context, cell: cell)
            drawPieces(&context, cell: cell)
            drawTargets(&context, cell: cell)
        }
        .aspectRatio(1, contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topLeading) { cueRing }
        .contentShape(.rect)
        .gesture(
            SpatialTapGesture().onEnded { value in
                guard width > 0 else { return }
                let cell = width / CGFloat(size)
                let column = Int(value.location.x / cell)
                let row = Int(value.location.y / cell)
                guard (0..<size).contains(column), (0..<size).contains(row) else { return }
                tap(square(atDrawn: row * size + column))
            }
        )
        // Crowns are drawn to fit an eighth of the board.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("The board")
        .accessibilityChildren { squaresForAccessibility }
    }

    // MARK: Geometry

    /// The board square drawn at a place, and the place a square is drawn at: the same when not turned.
    private func square(atDrawn place: Int) -> Int {
        turned ? size * size - 1 - place : place
    }

    private func rect(_ square: Int, _ cell: CGFloat) -> CGRect {
        let place = self.square(atDrawn: square)
        return CGRect(
            x: CGFloat(place % size) * cell, y: CGFloat(place / size) * cell, width: cell, height: cell)
    }

    @ViewBuilder private var cueRing: some View {
        if let cue, width > 0 {
            let frame = rect(cue, width / CGFloat(size))
            FirstMoveCue(.circle)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                .transition(.opacity)
        }
    }

    // MARK: Drawing

    private func drawSquares(_ context: inout GraphicsContext, cell: CGFloat) {
        let board = CGRect(x: 0, y: 0, width: cell * CGFloat(size), height: cell * CGFloat(size))
        context.fill(Path(board), with: .color(Ink.well))
        let stepped = Set(play.board.lastTurn.flatMap { [$0.from, $0.to] })
        for square in 0..<(size * size) where CheckersBoard.isDark(square) {
            let tint = Color.honeyDeep.opacity(Self.darkSquareOpacity)
            context.fill(Path(rect(square, cell)), with: .color(tint))
            if stepped.contains(square) {
                context.fill(Path(rect(square, cell)), with: .color(Color.honey.opacity(Self.lastTurnOpacity)))
            }
        }
    }

    private func drawPieces(_ context: inout GraphicsContext, cell: CGFloat) {
        for (square, piece) in play.board.squares.enumerated() {
            guard let piece else { continue }
            let frame = rect(square, cell)
            let radius = cell * Self.pieceScale / 2
            let disc = Path(ellipseIn: CGRect(
                x: frame.midX - radius, y: frame.midY - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .color(tint(of: piece.side)))
            context.stroke(disc, with: .color(Ink.text.opacity(0.22)), lineWidth: 1)
            let groove = radius * Self.grooveScale
            let inner = Path(ellipseIn: CGRect(
                x: frame.midX - groove, y: frame.midY - groove, width: groove * 2, height: groove * 2))
            context.stroke(inner, with: .color(Ink.heroInk.opacity(0.18)), lineWidth: 1.5)
            if piece.king {
                let crown = Text(Image(systemName: "crown.fill")).font(.ourioCallout).foregroundStyle(Ink.heroInk)
                context.draw(crown, at: CGPoint(x: frame.midX, y: frame.midY))
            }
        }
    }

    /// The picked piece, the partner's while they hold one, and the pieces that must capture.
    private func drawRings(_ context: inout GraphicsContext, cell: CGFloat) {
        func ring(_ square: Int, _ color: Color) {
            let frame = rect(square, cell).insetBy(dx: 2, dy: 2)
            context.stroke(Path(roundedRect: frame, cornerRadius: Space.xs), with: .color(color),
                           lineWidth: Self.ringWidth)
        }
        if play.isMyTurn, play.selected == nil, play.board.mustCapture {
            for from in Set(play.board.steps().map(\.from)) { ring(from, Color.honey) }
        }
        if let partner = play.partnerSquare { ring(partner, Self.theirs) }
        if let selected = play.selected { ring(selected, Color.honeyDeep) }
    }

    private func drawTargets(_ context: inout GraphicsContext, cell: CGFloat) {
        let radius = cell * Self.targetScale
        for target in play.targets {
            let frame = rect(target, cell)
            let dot = Path(ellipseIn: CGRect(
                x: frame.midX - radius, y: frame.midY - radius, width: radius * 2, height: radius * 2))
            context.fill(dot, with: .color(Color.honeyDeep))
        }
    }

    private func tint(of side: CheckersSide) -> Color {
        side == play.mine ? Self.mine : Self.theirs
    }

    // MARK: VoiceOver and UI tests

    /// One element per dark square over the place it is drawn, each a button that taps it.
    private var squaresForAccessibility: some View {
        VStack(spacing: 0) {
            ForEach(0..<size, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<size, id: \.self) { column in
                        let square = square(atDrawn: row * size + column)
                        if CheckersBoard.isDark(square) {
                            Color.clear
                                .accessibilityElement()
                                .accessibilityLabel(label(of: square, row: row, column: column))
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAddTraits(play.selected == square ? .isSelected : [])
                                .accessibilityIdentifier("checkers-\(square)")
                                .accessibilityAction { tap(square) }
                        } else {
                            Color.clear.accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }

    private func label(of square: Int, row: Int, column: Int) -> String {
        let place = "Row \(size - row), column \(column + 1)"
        guard let piece = play.board.squares[square] else {
            return play.targets.contains(square) ? "\(place), move here" : place
        }
        let whose = play.seat.together
            ? (piece.side == .dark ? "honey" : "lilac")
            : (piece.side == play.mine ? "your" : "their")
        return "\(place), \(whose) \(piece.king ? "king" : "piece")"
    }
}
