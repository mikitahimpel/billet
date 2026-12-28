import Design
import ProfileInterface
import FeatureStory
import StoryInterface
import SwiftUI
import UIKit

/// The case on the corkboard: one card for the case file, and one more for the latest souvenir once an ending has
/// been heard. Both open the case sheet.
enum CasePin {
    private static let caseID = UUID(uuidString: "5EC4E71F-0000-4000-8000-000000000001")!
    private static let souvenirID = UUID(uuidString: "5EC4E71F-0000-4000-8000-000000000002")!

    static func owns(_ id: UUID) -> Bool { id == caseID || id == souvenirID }

    static func count(_ state: CaseMachine.State) -> Int {
        guard let book = state.book else { return 0 }
        return book.season.latestSouvenir == nil ? 1 : 2
    }

    /// What shows on the cards, so a change redraws them.
    static func key(_ state: CaseMachine.State) -> [String] {
        guard let book = state.book else { return [] }
        let face = face(book)
        return ["case \(face.title) \(face.line) \(book.season.latestSouvenir?.id ?? "")"]
    }

    @MainActor
    static func pins(_ state: CaseMachine.State, cat: String, partner: PartnerWords) -> [BoardPin] {
        guard let book = state.book else { return [] }
        let face = face(book)
        let fill = { (text: String) in partner.filling("{partner}", in: Episode.filled(text, cat: cat, partner: "{partner}")) }
        var pins = [pin(caseID, CaseFace(title: fill(face.title), line: fill(face.line), symbol: "magnifyingglass"))]
        if let souvenir = book.season.latestSouvenir {
            pins.append(pin(souvenirID, CaseFace(title: souvenir.name, line: souvenir.note, symbol: souvenir.symbol)))
        }
        return pins.compactMap { $0 }
    }

    @MainActor
    private static func pin(_ id: UUID, _ face: CaseFace) -> BoardPin? {
        let renderer = ImageRenderer(content: face)
        renderer.scale = 2
        return renderer.uiImage.map { BoardPin(id: id, face: $0, size: [0.12, 0.12]) }
    }

    /// The case card's words, before the names are filled in: the season's case, the next one while it waits, or
    /// the whole casebook once every ending is heard.
    private static func face(_ book: CaseMachine.Book) -> (title: String, line: String) {
        let season = book.season
        switch season.chapter {
        case .playing(let index):
            return (book.casebook.episodes[index].title, line(season.cases[index]))
        case .between(let finished, _):
            let next = book.casebook.episodes.indices.contains(finished + 1) ? finished + 1 : finished
            return (book.casebook.episodes[next].title, "A new case, on its way.")
        case .finale:
            return (book.casebook.title, "Every case solved, and kept here.")
        }
    }

    private static func line(_ progress: CaseProgress) -> String {
        switch progress.stage {
        case .clues:
            return progress.beats.contains { $0.isWaiting } ? "Something is different in the room." : "{cat} is working on it."
        case .naming: return "Who has it? Name a suspect."
        case .named: return "Waiting for {partner}'s answer."
        case .readyToTell: return "Both answers are in."
        case .told: return "Case closed."
        }
    }
}

private struct CaseFace: View {
    let title: String
    let line: String
    let symbol: String

    var body: some View {
        VStack(spacing: Space.s) {
            Image(systemName: symbol).font(.ourioLargeTitle)
            Text(title).font(.ourioHeadline).multilineTextAlignment(.center)
            Text(line).font(.ourioCaption).multilineTextAlignment(.center)
        }
        .foregroundStyle(Ink.heroInk)
        .padding(Space.l)
        .frame(width: 240)
        .aspectRatio(1, contentMode: .fit)
        .background(Ink.paper)
    }
}
