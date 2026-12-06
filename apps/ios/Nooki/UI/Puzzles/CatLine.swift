import Design
import SwiftUI

/// The cat's line beside their portrait. In play the bubble keeps room for a set number of lines whatever it
/// says, so a short line and a long one leave the board and the controls under it in one place.
struct CatLine: View {
    let state: HomeState
    let line: String
    /// False under `PuzzleIntroArt`, which already shows the cat who speaks.
    var avatar = true
    /// False for a line that never changes on its screen (an intro, a pick list), which takes its own height.
    var keepsRoom = true

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The longest line in play, "Everything is on, but Tofu can't get up. Take something off and try another
    /// spot.", fills three lines on an SE at the default text size.
    static let roomLines = 3
    /// At accessibility sizes the same line needs more rows; past `accessibility2` the bubble stops growing.
    static let roomLinesLargeText = 5
    /// A line longer than its room shrinks this far before it is cut.
    static let shrinkFloor = 0.75

    private var lines: Int { typeSize.isAccessibilitySize ? Self.roomLinesLargeText : Self.roomLines }

    var body: some View {
        HStack(alignment: .top, spacing: Space.s) {
            if avatar, let hero = state.thumbnail("Hero-\(state.coatName)", 256) {
                Image(uiImage: hero)
                    .resizable()
                    .scaledToFill()
                    .frame(width: Size.cardMark, height: Size.cardMark)
                    .corners(.inner)
                    .accessibilityHidden(true)
            }
            SpeechBubble {
                if keepsRoom {
                    room.overlay(alignment: .leading) {
                        said
                            .lineLimit(lines)
                            .minimumScaleFactor(Self.shrinkFloor)
                    }
                } else {
                    said.fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("puzzleCatLine")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// An empty text `lines` rows tall across the whole bubble: the room the line is laid in, centred.
    private var room: some View {
        Text(verbatim: " ")
            .font(.ourioCallout)
            .lineLimit(lines, reservesSpace: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
    }

    private var said: some View {
        Text(line)
            .font(.ourioCallout)
            .foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.opacity)
            .animation(Motion.fade(Motion.quick), value: line)
    }
}
