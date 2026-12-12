import Design
import FeaturePuzzles
import SwiftUI
import Testing
@testable import Billet

/// The cat's line over a game board keeps one height whatever it says, so the board under it never moves when
/// the line changes: A way up's shelf under its shortest and longest lines, on the smallest and the largest
/// phone, at the default and the largest text. Laid out in a window, without launching the app.
@MainActor @Suite(.serialized) struct CatLineRoomTests {
    nonisolated enum Screen: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case iPhone, se, proMax = "Pro Max", seLargeText = "SE, xxxLarge text", seLargestText = "SE, largest text"

        var testDescription: String { rawValue }

        @MainActor var phone: HostedLayout.Phone {
            switch self {
            case .iPhone: .iPhone
            case .se: .se
            case .proMax: Self.proMaxPhone
            case .seLargeText: Self.with(.se, .xxxLarge)
            case .seLargestText: HostedLayout.Phone.se.largestText()
            }
        }

        @MainActor private static let proMaxPhone = HostedLayout.Phone(
            size: CGSize(width: 440, height: 956), safeArea: UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0))

        @MainActor private static func with(_ phone: HostedLayout.Phone, _ size: DynamicTypeSize) -> HostedLayout.Phone {
            var copy = phone
            copy.dynamicType = size
            return copy
        }
    }

    private static let shortest = "Something is already there."
    private static let longest = "Everything is on, but Tofu can't get up. Take something off and try another spot."
    /// Longer than any line the game says, with a long name: it shrinks into the same room.
    private static let overlong = "Bartholomew-Alexander just opened the shelf, and Bartholomew-Alexander wants to "
        + "know where every one of the things should go before the cat climbs up to the nook."

    private static let board = ShelfBoard(level: ShelfLevel.make(seed: 76))

    private func turn(saying line: String) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            CatLine(state: HomeState(stores: .live(events: .none, directory: scratchFolder())), line: line)
            ShelfBoardCanvas(board: Self.board, isMine: { _ in true }) { _ in }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("shelfBoard")
        }
        .padding(.horizontal, Space.gutter)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func frames(saying line: String, on screen: Screen) throws -> (line: CGRect, board: CGRect) {
        let layout = HostedLayout(turn(saying: line), phone: screen.phone)
        let said = try #require(layout.waitForElement(id: "puzzleCatLine"), "no cat line").frame
        let board = try #require(layout.waitForElement(id: "shelfBoard"), "no shelf").frame
        return (said, board)
    }

    @Test(arguments: Screen.allCases)
    func theShelfStaysPutWhenTheLineChanges(screen: Screen) throws {
        let short = try frames(saying: Self.shortest, on: screen)
        let long = try frames(saying: Self.longest, on: screen)
        let over = try frames(saying: Self.overlong, on: screen)
        #expect(abs(short.board.minY - long.board.minY) < 0.5, "shelf at \(short.board) and \(long.board)")
        #expect(abs(short.board.minY - over.board.minY) < 0.5, "shelf at \(short.board) and \(over.board)")
        #expect(abs(short.board.height - long.board.height) < 0.5, "shelf \(short.board) and \(long.board)")
        #expect(abs(short.line.height - long.line.height) < 0.5, "bubble \(short.line) and \(long.line)")
        #expect(abs(short.line.width - long.line.width) < 0.5, "bubble \(short.line) and \(long.line)")
    }
}
