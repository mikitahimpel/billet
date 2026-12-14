import Foundation
import MomentsInterface
import Testing

@testable import Billet

@MainActor
struct PastPairsTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func write(_ json: String, to path: String) throws {
        let file = directory.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: file)
    }

    @Test func aPairsNotesAndMomentsMoveIntoAnEntryTheStoresCanRead() throws {
        let notes = NoteStore(directory: directory)
        _ = notes.add(text: "hi", paper: .butter, author: "user-me")
        try write("[]", to: "Moments/moments.json")
        let past = PastPairs(directory: directory)

        let entry = try #require(past.archive(.pair, at: Date(timeIntervalSince1970: 1_000)))
        notes.reload()
        #expect(notes.notes.isEmpty)
        #expect(NoteStore(directory: entry.folder).notes.map(\.text) == ["hi"])
        // An empty index is nothing to keep, so it stays where it was.
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "Moments/moments.json").path()))
        #expect(past.entries() == [entry])
    }

    @Test func nothingToKeepMakesNoEntry() {
        let past = PastPairs(directory: directory)
        #expect(past.archive(.beforePairing) == nil)
        #expect(past.entries().isEmpty)
    }

    @Test func entriesAreNewestFirstAndDeleteRemovesOne() throws {
        let past = PastPairs(directory: directory)
        try write(#"[{"id":"6F1B2C3D-0000-4000-8000-000000000001","author":"a","date":0,"text":"x","paper":"sky"}]"#,
                  to: "Notes/notes.json")
        let older = try #require(past.archive(.beforePairing, at: Date(timeIntervalSince1970: 1_000)))
        try write(#"[{"id":"6F1B2C3D-0000-4000-8000-000000000002","author":"a","date":0,"text":"y","paper":"sky"}]"#,
                  to: "Notes/notes.json")
        let newer = try #require(past.archive(.pair, at: Date(timeIntervalSince1970: 2_000)))
        #expect(past.entries().map(\.id) == [newer.id, older.id])

        past.delete(newer)
        #expect(past.entries().map(\.id) == [older.id])
    }

    @Test func thePairFilesThatShowThePartnerGo() throws {
        for path in PastPairs.pairFiles { try write("{}", to: path) }
        PastPairs(directory: directory).clearPairFiles()
        for path in PastPairs.pairFiles {
            #expect(!FileManager.default.fileExists(atPath: directory.appending(path: path).path()))
        }
    }
}
