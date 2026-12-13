import Foundation
import Pet

/// The rare gestures the room asks of her on its own events: a wave hello, a lick of the lips after eating, a happy
/// wriggle, a roll onto her back or a hug of the hand under a long stroke, a happy wriggle at a meal, a headbutt into a
/// stroke while she stands, a startle at a tap beside her. Each waits a little for her to be free to do it and is
/// dropped after that, and none comes again within its own gap, so they stay rare.
struct CatCues {
    enum Cue: CaseIterable {
        case wave, lickLips, happy, rollOver, grab, headbutt, startle

        var action: CatAction {
            switch self {
            case .wave: .wave
            case .lickLips: .lickLips
            case .happy: .happy
            case .rollOver: .rollOver
            case .grab: .grab
            case .headbutt: .headbutt
            case .startle: .startle
            }
        }

        /// Seconds after one before another of its kind may come.
        var gap: Double {
            switch self {
            case .wave, .rollOver, .grab: 600
            case .lickLips, .happy: 120
            case .startle, .headbutt: 180
            }
        }

        /// Seconds it waits for her to be free before it is dropped; a startle that can't come at once isn't one.
        var patience: Double {
            switch self {
            case .wave: 8
            case .lickLips, .happy, .rollOver, .grab: 6
            case .headbutt: 1.5
            case .startle: 0.5
            }
        }
    }

    private var due: [(cue: Cue, at: Double)] = []
    private var last: [Cue: Double] = [:]

    /// Whether `cue` may come at `now`: none of its kind within its gap.
    func allows(_ cue: Cue, at now: Double) -> Bool {
        last[cue].map { now - $0 >= cue.gap } ?? true
    }

    /// Asks for `cue` from `delay` seconds after `now`, unless one is already waiting or its gap isn't over.
    mutating func ask(_ cue: Cue, at now: Double, after delay: Double = 0) {
        guard allows(cue, at: now), !due.contains(where: { $0.cue == cue }) else { return }
        due.append((cue, now + delay))
    }

    /// Counts `cue` as come at `now`, as when something else stood in for it.
    mutating func mark(_ cue: Cue, at now: Double) {
        last[cue] = now
        due.removeAll { $0.cue == cue }
    }

    /// The first cue due at `now` that she `can` do, counted as come; cues waited for too long are dropped.
    mutating func next(at now: Double, can: (Cue) -> Bool) -> Cue? {
        due.removeAll { now - $0.at > $0.cue.patience }
        guard let index = due.firstIndex(where: { now >= $0.at && can($0.cue) }) else { return nil }
        let cue = due[index].cue
        mark(cue, at: now)
        return cue
    }
}
