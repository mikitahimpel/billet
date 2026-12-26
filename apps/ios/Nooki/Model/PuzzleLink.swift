import Design
import FeaturePuzzles
import Foundation
import PuzzlesInterface
import WidgetBridge
import Wire

extension AppSettings {
    /// Labs: this phone shows the puzzles whatever the `pair-puzzles` experiment says.
    nonisolated static let puzzlesLabsKey = "labs.puzzles"
    /// Where the puzzles of a phone without a partner are kept.
    nonisolated static let localPuzzlesKey = "puzzles.local"
}

/// Whether the Us tab shows Sudoku for two and A way up: the `pair-puzzles` experiment, or in a Labs
/// build the phone's own switch, which starts on there. A Release build follows the server alone.
enum PuzzlesGate {
    static func isOn(remote: RemoteFlags, defaults: UserDefaults = .standard) -> Bool {
        if PuzzlesVariant.resolved(remote: remote).isOn { return true }
        #if DEBUG || LABS_YES
        return defaults.object(forKey: AppSettings.puzzlesLabsKey) as? Bool ?? true
        #else
        return false
        #endif
    }
}

/// Whether the Us tab shows Two keys: the `two-keys` flag, or in a Labs build the Puzzles switch, which
/// starts on there. A Release build follows the server alone.
enum KeysGate {
    static func isOn(remote: RemoteFlags, defaults: UserDefaults = .standard) -> Bool {
        if remote.variant(of: Experiments.twoKeys) == "on" { return true }
        #if DEBUG || LABS_YES
        return defaults.object(forKey: AppSettings.puzzlesLabsKey) as? Bool ?? true
        #else
        return false
        #endif
    }
}

/// Whether the Us tab shows Checkers: the `checkers` flag, or in a Labs build the Puzzles switch, which starts on
/// there. A Release build follows the server alone.
enum CheckersGate {
    static func isOn(remote: RemoteFlags, defaults: UserDefaults = .standard) -> Bool {
        if remote.variant(of: Experiments.checkers) == "on" { return true }
        #if DEBUG || LABS_YES
        return defaults.object(forKey: AppSettings.puzzlesLabsKey) as? Bool ?? true
        #else
        return false
        #endif
    }
}

/// The room socket's puzzle frames, handed to the one game screen open. A frame with no screen open
/// is dropped: a screen fetches the round when it opens.
@MainActor
final class PuzzleRelay {
    var moved: ((PuzzleGame, String, PuzzleMove) -> Void)?
    var cursor: ((PuzzleGame, String, PuzzleCursor) -> Void)?
    /// The partner's last socket closed.
    var partnerAway: (() -> Void)?
    /// This phone's socket opened again.
    var online: (() -> Void)?

    func received(_ game: PairGameKind, _ round: PairGameRoundId, _ move: PairGameMove) {
        moved?(game.puzzle, round.rawValue, move.puzzle)
    }

    func received(_ game: PairGameKind, _ round: PairGameRoundId, cursor at: Int) {
        cursor?(game.puzzle, round.rawValue, PuzzleCursor(wire: at))
    }

    /// Lets go of a screen's handlers when it closes.
    func clear() {
        moved = nil
        cursor = nil
        partnerAway = nil
        online = nil
    }
}

/// The puzzles of a phone without a partner, or without a server: kept in the app's defaults.
enum LocalPuzzles {
    @MainActor static let shared = LocalPuzzleRounds(saved: load(), save: save)

    nonisolated private static func load() -> [PuzzleGame: PuzzleRound] {
        guard let data = UserDefaults.standard.data(forKey: AppSettings.localPuzzlesKey),
              let rounds = try? JSONDecoder().decode([PuzzleRound].self, from: data)
        else { return [:] }
        return Dictionary(rounds.map { ($0.game, $0) }, uniquingKeysWith: { _, last in last })
    }

    nonisolated private static func save(_ rounds: [PuzzleGame: PuzzleRound]) {
        let data = try? JSONEncoder().encode(Array(rounds.values))
        UserDefaults.standard.set(data, forKey: AppSettings.localPuzzlesKey)
    }
}
