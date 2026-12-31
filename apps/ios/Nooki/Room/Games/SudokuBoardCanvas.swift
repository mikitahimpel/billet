import Design
import FeaturePuzzles
import SwiftUI

/// The sudoku board: givens in heavy type, each partner's digits on their own wash, pencil marks
/// small in the corners of their cell, a soft line under a clash and a paw where the cat found a
/// digit that is not right yet. A tap is reported as a cell, 0 to 80 in reading order.
struct SudokuBoardCanvas: View {
    let play: SudokuMachine.Play
    /// The cell the first move starts from, ringed until it is played.
    var cue: Int?
    let tap: (Int) -> Void

    @State private var width: CGFloat = 0

    /// Washes stay light so a digit on them keeps its contrast.
    static let washOpacity = 0.24
    private static let ringWidth: CGFloat = 2.5

    static let mine = Color.honey
    static let theirs = Color.lilac

    var body: some View {
        Canvas { context, size in
            let cell = size.width / 9
            drawCells(&context, cell: cell)
            drawLines(&context, size: size, cell: cell)
            drawRings(&context, cell: cell)
        }
        .aspectRatio(1, contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topLeading) { cueRing }
        .contentShape(.rect)
        .gesture(
            SpatialTapGesture().onEnded { value in
                guard width > 0 else { return }
                let cell = width / 9
                let column = Int(value.location.x / cell)
                let row = Int(value.location.y / cell)
                guard (0..<9).contains(column), (0..<9).contains(row) else { return }
                tap(row * 9 + column)
            }
        )
        // Digits are drawn to fit a ninth of the board; the largest sizes would spill over the lines.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement()
        .accessibilityLabel("The board")
        .accessibilityValue("\(play.board.empties) cells to go")
    }

    @ViewBuilder private var cueRing: some View {
        if let cue, width > 0 {
            let cell = width / 9
            FirstMoveCue()
                .frame(width: cell, height: cell)
                .offset(x: CGFloat(cue % 9) * cell, y: CGFloat(cue / 9) * cell)
                .transition(.opacity)
        }
    }

    private func rect(_ index: Int, _ cell: CGFloat) -> CGRect {
        CGRect(x: CGFloat(index % 9) * cell, y: CGFloat(index / 9) * cell, width: cell, height: cell)
    }

    private func drawCells(_ context: inout GraphicsContext, cell: CGFloat) {
        let board = play.board
        let grid = board.grid
        let selectedDigit = play.selected.map { grid[$0] } ?? 0
        let clashes = board.clashes
        context.fill(Path(CGRect(x: 0, y: 0, width: cell * 9, height: cell * 9)), with: .color(Ink.well))
        for index in 0..<81 {
            let square = rect(index, cell)
            if let selected = play.selected, SudokuGrid.peers[selected].contains(index) {
                context.fill(Path(square), with: .color(Ink.separator.opacity(0.5)))
            }
            if let entry = board.entries[index] {
                let tint = play.isMine(entry) ? Self.mine : Self.theirs
                context.fill(Path(square.insetBy(dx: 1, dy: 1)), with: .color(tint.opacity(Self.washOpacity)))
            }
            let digit = grid[index]
            if digit != 0, digit == selectedDigit, index != play.selected {
                context.fill(Path(square.insetBy(dx: 1, dy: 1)), with: .color(Color.honey.opacity(0.4)))
            }
            if digit != 0 {
                let given = board.puzzle.isGiven(index)
                let text = given
                    ? Text("\(digit)").font(.ourioTitle.weight(.bold)).foregroundStyle(Ink.text)
                    : Text("\(digit)").font(.ourioTitle).foregroundStyle(Ink.accentText)
                context.draw(text, at: CGPoint(x: square.midX, y: square.midY))
                if clashes.contains(index), !board.puzzle.isGiven(index) {
                    drawClash(&context, under: square)
                }
                if play.sniffed.contains(index) {
                    let paw = Text(Image(systemName: "pawprint.fill")).font(.ourioMicro)
                        .foregroundStyle(Color.honeyDeep)
                    context.draw(paw, at: CGPoint(x: square.maxX - cell * 0.2, y: square.minY + cell * 0.2))
                }
            } else {
                drawMarks(&context, board.shownMarks(at: index), in: square)
            }
        }
    }

    /// A dotted line under the digit: noticed, never refused.
    private func drawClash(_ context: inout GraphicsContext, under square: CGRect) {
        var line = Path()
        let y = square.maxY - square.height * 0.16
        line.move(to: CGPoint(x: square.minX + square.width * 0.28, y: y))
        line.addLine(to: CGPoint(x: square.maxX - square.width * 0.28, y: y))
        context.stroke(line, with: .color(Color.honeyDeep),
                       style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 4]))
    }

    private func drawMarks(_ context: inout GraphicsContext, _ marks: Set<Int>, in square: CGRect) {
        let third = square.width / 3
        for digit in marks {
            let x = square.minX + (CGFloat((digit - 1) % 3) + 0.5) * third
            let y = square.minY + (CGFloat((digit - 1) / 3) + 0.5) * third
            context.draw(Text("\(digit)").font(.ourioMicro).foregroundStyle(Ink.textSecondary),
                         at: CGPoint(x: x, y: y))
        }
    }

    private func drawLines(_ context: inout GraphicsContext, size: CGSize, cell: CGFloat) {
        var thin = Path()
        var thick = Path()
        func add(_ line: Int, to path: inout Path) {
            let at = CGFloat(line) * cell
            path.move(to: CGPoint(x: at, y: 0))
            path.addLine(to: CGPoint(x: at, y: size.height))
            path.move(to: CGPoint(x: 0, y: at))
            path.addLine(to: CGPoint(x: size.width, y: at))
        }
        for line in 0...9 {
            if line % 3 == 0 { add(line, to: &thick) } else { add(line, to: &thin) }
        }
        context.stroke(thin, with: .color(Ink.separator), lineWidth: 1)
        context.stroke(thick, with: .color(Ink.textTertiary), lineWidth: 2)
    }

    /// This phone's cell, and the partner's while they have the board open.
    private func drawRings(_ context: inout GraphicsContext, cell: CGFloat) {
        if let partner = play.partnerCell {
            let ring = Path(roundedRect: rect(partner, cell).insetBy(dx: 2, dy: 2), cornerRadius: Space.xs)
            context.stroke(ring, with: .color(Self.theirs), lineWidth: Self.ringWidth)
        }
        if let selected = play.selected {
            let ring = Path(roundedRect: rect(selected, cell).insetBy(dx: 2, dy: 2), cornerRadius: Space.xs)
            context.stroke(ring, with: .color(Color.honeyDeep), lineWidth: Self.ringWidth)
        }
    }
}
