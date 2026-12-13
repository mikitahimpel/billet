import Foundation
import Persistence
import Wire

/// The pair's newest drawings, both partners', as the Messages extension offers them as stickers. The app adds to it
/// whenever it sees a drawing note; the extension only reads it.
public struct StickerDrawings: Codable, Hashable, Sendable {
  public struct Entry: Codable, Hashable, Sendable {
    public let noteID: String
    public let sentAt: Date
    public let compact: CompactStrokes

    public init(noteID: String, sentAt: Date, compact: CompactStrokes) {
      self.noteID = noteID
      self.sentAt = sentAt
      self.compact = compact
    }

    /// The drawing in `note`, by either partner, or nil for any other note.
    public init?(_ note: Wire.Note) {
      guard case .drawing(let id, _, let sentAt, let compact, _, _, _, _) = note else { return nil }
      self.init(
        noteID: id.rawValue, sentAt: Date(timeIntervalSince1970: Double(sentAt) / 1000),
        compact: compact)
    }
  }

  /// Newest first.
  public private(set) var entries: [Entry]

  public static let path = "Drawings/stickers.json"
  /// Messages shows the browser as a grid; past a few screens of it nobody scrolls, and each sticker is a PNG the
  /// extension renders and keeps.
  public static let limit = 60

  public init(entries: [Entry] = []) {
    self.entries = entries
  }

  public static func load() -> StickerDrawings { SharedFile.read(Self.self, from: path) ?? .init() }

  /// `entries` merged in, one per note, newest first and at most `limit`.
  public func adding(_ new: [Entry]) -> StickerDrawings {
    var byNote: [String: Entry] = [:]
    for entry in entries + new {
      byNote[entry.noteID] = entry
    }
    let newest = byNote.values.sorted { ($0.sentAt, $0.noteID) > ($1.sentAt, $1.noteID) }
    return StickerDrawings(entries: Array(newest.prefix(Self.limit)))
  }

  /// Adds the drawings among `notes` to the saved ones. Returns whether anything changed.
  @discardableResult
  public static func save(_ notes: [Wire.Note]) -> Bool {
    let new = notes.compactMap(Entry.init)
    guard !new.isEmpty else { return false }
    let saved = load()
    let updated = saved.adding(new)
    guard updated != saved else { return false }
    SharedFile.write(updated, to: path)
    return true
  }
}
