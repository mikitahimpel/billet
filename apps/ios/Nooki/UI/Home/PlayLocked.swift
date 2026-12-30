import BilletKit
import Design
import FeatureShop
import Foundation
import RoomInterface
import SwiftUI
import Transport
import Wire

extension PlayPlace {
    /// The chest's Plus games for the pair, from `GET /v1/play`. Its 404 means the place is off for this pair or
    /// build, and every game stays open.
    @MainActor
    static func accessStore(_ api: APIClient) -> Store<PlayAccessMachine> {
        Store(initial: PlayAccessMachine.initial) { output in
            switch output {
            case .fetch:
                #if DEBUG
                if let seeded = seededAccess { return .answered(seeded) }
                #endif
                do throws(TransportError) {
                    return .answered(try await api.play())
                } catch {
                    return error == .api(.notFound) ? .off : .failed
                }
            }
        }
    }

    #if DEBUG
    /// `-playAccess locked` (or `freeGameLeft`, `plus`, `free`): every Plus game with that access, to look at the
    /// sheet's states without a server.
    nonisolated private static var seededAccess: PlayResponse? {
        guard let raw = UserDefaults.standard.string(forKey: "playAccess"),
              let access = PlayAccess(rawValue: raw) else { return nil }
        let plus: PlayPlus = switch access {
        case .free: .closed
        case .plus: .active
        case .freeGameLeft, .locked: .offered
        }
        return PlayResponse(plus: plus, games: Wire.PlayGame.allCases.map { PlayGameAccess(game: $0, access: access) })
    }
    #endif
}

extension PlayGame {
    /// The Plus game this is, or nil for a game that stays free.
    var plus: Wire.PlayGame? {
        switch self {
        case .sudoku: .sudoku
        case .shelf: .shelf
        case .keys: .keys
        case .checkers: .checkers
        case .hideAndSeek: .mischief
        case .mystery: .story
        case .drawGuess, .kitchen: nil
        }
    }
}

/// Whether a new game of a Plus game may start on this phone, as the server last said. Set once at Home, so every
/// way into a game (the chest, the Us tab, the cat's sheet) reads the same.
struct PlayGate: Equatable, Sendable {
    var access: PlayAccessMachine.State = .unknown

    func allowsNew(_ game: Wire.PlayGame) -> Bool {
        PlayTap.newGame(access.access(of: game)) == .open
    }
}

extension EnvironmentValues {
    @Entry var playGate = PlayGate()
}

/// A game whose locked page is up.
struct LockedPlay: Identifiable {
    let game: Wire.PlayGame
    var id: Wire.PlayGame { game }
}

extension Wire.PlayGame {
    var title: String {
        switch self {
        case .sudoku: "Sudoku for two"
        case .shelf: "A way up"
        case .keys: "Two keys"
        case .checkers: "Checkers"
        case .mischief: "Hide & seek"
        case .story: "The mystery"
        }
    }

    /// What the locked page says: the free game is played, and what Plus adds. Calm, no countdown.
    var lockedLine: String {
        switch self {
        case .story:
            "You've played your free case. With Ourio Plus you both open every case after it."
        case .sudoku, .shelf, .keys, .checkers, .mischief:
            "You've played your free game of \(title). With Ourio Plus you both play as many as you like, "
                + "of every game here."
        }
    }
}

/// A game's page once its free game is played (docs/games-in-room.md#the-locked-page): what Plus adds, then
/// "See Ourio Plus" and "Not now". No blur, no board, no countdown.
struct PlayLockedSheet: View {
    let game: Wire.PlayGame
    let state: HomeState

    @Environment(PlusModel.self) private var plus: PlusModel?
    @Environment(\.dismiss) private var dismiss
    @State private var showsPlus = false

    var body: some View {
        BilletSheet(game.title, size: .fit) {
            VStack(alignment: .leading, spacing: Space.section) {
                GameIntro(game.lockedLine) { PuzzleIntroArt(state: state) }
                GroupedSection(header: "With Ourio Plus") {
                    Row("Every game in Play together", detail: "As often as you like, and every new case.",
                        symbol: "dice.fill", tint: .honey)
                    Row("A parcel every month", detail: "One thing to keep, from the Shop or the Plus collection.",
                        symbol: "shippingbox.fill", tint: .honey)
                    Row("One of you pays", detail: "You both have it, on both phones.",
                        symbol: "heart.fill", tint: .blushPink)
                }
            }
        } primary: {
            PrimaryButton("See Ourio Plus") { showsPlus = true }
                .accessibilityIdentifier("playLockedPlus")
        } secondary: {
            SecondaryButton("Not now", style: .quiet) { dismiss() }
        }
        .sheet(isPresented: $showsPlus) {
            if let plus {
                PlusSheet(model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
                          placement: .gamesChest, listsGames: true)
            }
        }
        .accessibilityIdentifier("playLocked")
    }
}

/// Puts a game's locked page over the view that asked for it.
struct PlayLockedPresenting: ViewModifier {
    @Binding var locked: LockedPlay?
    let state: HomeState

    func body(content: Content) -> some View {
        content.sheet(item: $locked) { locked in PlayLockedSheet(game: locked.game, state: state) }
    }
}

extension View {
    func playLockedPage(_ locked: Binding<LockedPlay?>, state: HomeState) -> some View {
        modifier(PlayLockedPresenting(locked: locked, state: state))
    }
}
