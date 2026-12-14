import Foundation
import Persistence

/// Notes, photos and moments that belong to no current pair, kept read-only on this phone until deleted: a pair's, once
/// it ended, and a joiner's from before they paired, which never go to the new partner. Each entry is the app group's
/// `Notes` and `Moments` folders as they were, so `NoteStore` and `MomentStore` read it as they read the live ones.
struct PastPairs {
    enum Kind: String, Codable, Hashable {
        /// A pair that ended.
        case pair
        /// This phone's own, from before it joined a partner.
        case beforePairing
    }

    struct Entry: Identifiable, Hashable {
        let id: String
        let kind: Kind
        let ended: Date
        /// Holds `Notes` and `Moments`, as the app group does.
        let folder: URL
    }

    static let folderName = "Past pairs"
    /// The folders an entry takes from the app group.
    static let kept = ["Notes", "Moments"]

    let directory: URL

    private var root: URL { directory.appending(path: Self.folderName, directoryHint: .isDirectory) }

    /// Moves the live notes and moments into a new entry, leaving the app group without them. Nothing to keep, no
    /// entry. The live stores read empty after their next `reload()`.
    @discardableResult
    func archive(_ kind: Kind, at date: Date = .now) -> Entry? {
        // Store writes wait a moment before they land; one landing after the move would bring the notes back.
        SharedFile.flush()
        let files = FileManager.default
        let present = Self.kept.filter { hasContent(directory.appending(path: $0)) }
        guard !present.isEmpty else { return nil }
        let id = "\(kind.rawValue)-\(Int(date.timeIntervalSince1970))"
        let folder = root.appending(path: id, directoryHint: .isDirectory)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in present {
                try files.moveItem(at: directory.appending(path: name), to: folder.appending(path: name))
            }
        } catch {
            return nil
        }
        return Entry(id: id, kind: kind, ended: date, folder: folder)
    }

    /// What a pair leaves on the phone besides its notes and moments, which shows the partner and nothing else: the
    /// drawing widget's last drawing, the partner's mood and the widget's last activity.
    static let pairFiles = ["Drawings/latest.json", "Couple/moods.json", "Couple/widget-activity.json"]

    func clearPairFiles() {
        for path in Self.pairFiles { try? FileManager.default.removeItem(at: directory.appending(path: path)) }
    }

    /// Newest first.
    func entries() -> [Entry] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))) ?? []
        return names.compactMap(entry(named:)).sorted { $0.ended > $1.ended }
    }

    func delete(_ entry: Entry) {
        try? FileManager.default.removeItem(at: entry.folder)
    }

    private func entry(named name: String) -> Entry? {
        let parts = name.split(separator: "-", maxSplits: 1)
        guard parts.count == 2, let kind = Kind(rawValue: String(parts[0])), let seconds = TimeInterval(parts[1])
        else { return nil }
        let folder = root.appending(path: name, directoryHint: .isDirectory)
        return Entry(id: name, kind: kind, ended: Date(timeIntervalSince1970: seconds), folder: folder)
    }

    /// A folder whose index lists something. Its images alone, with an empty index, are nothing anyone can see.
    private func hasContent(_ folder: URL) -> Bool {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        guard let index = items.first(where: { $0.hasSuffix(".json") }),
              let data = try? Data(contentsOf: folder.appending(path: index)),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any]
        else { return false }
        return !list.isEmpty
    }
}
