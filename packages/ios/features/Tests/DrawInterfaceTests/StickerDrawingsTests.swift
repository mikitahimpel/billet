import Foundation
import Testing
import Wire

@testable import DrawInterface

/// The sticker list keeps one entry per note, newest first, and never grows past its limit.
@Suite struct StickerDrawingsTests {
  private let empty = CompactStrokes(strokes: [])

  private func entry(_ id: String, at seconds: TimeInterval) -> StickerDrawings.Entry {
    .init(noteID: id, sentAt: Date(timeIntervalSince1970: seconds), compact: empty)
  }

  @Test func newestComeFirst() {
    let drawings = StickerDrawings().adding([
      entry("a", at: 1), entry("c", at: 3), entry("b", at: 2),
    ])
    #expect(drawings.entries.map(\.noteID) == ["c", "b", "a"])
  }

  @Test func aNoteSeenTwiceIsKeptOnce() {
    let drawings = StickerDrawings().adding([entry("a", at: 1)]).adding([entry("a", at: 1)])
    #expect(drawings.entries.map(\.noteID) == ["a"])
  }

  @Test func theOldestFallOffPastTheLimit() {
    let many = (0..<(StickerDrawings.limit + 5)).map { entry("n\($0)", at: TimeInterval($0)) }
    let drawings = StickerDrawings().adding(many)
    #expect(drawings.entries.count == StickerDrawings.limit)
    #expect(drawings.entries.first?.noteID == "n\(StickerDrawings.limit + 4)")
    #expect(!drawings.entries.contains { $0.noteID == "n0" })
  }

  @Test func onlyDrawingNotesBecomeStickers() throws {
    let text = Wire.Note.text(
      id: NoteId("t"), author: UserId("u"), sentAt: 1_000,
      text: try #require(NoteText(validating: "hi")))
    let drawing = Wire.Note.drawing(
      id: NoteId("d"), author: UserId("u"), sentAt: 2_000, compact: empty,
      image: MediaKey("k"))
    #expect(StickerDrawings.Entry(text) == nil)
    #expect(StickerDrawings.Entry(drawing)?.sentAt == Date(timeIntervalSince1970: 2))
  }
}
