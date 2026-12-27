import BilletKit
import CoreGraphics

/// A tab as the tab bar shows it, in `allCases` order, left to right, each in an equal slot.
nonisolated extension HomeTab {
    var title: String {
        switch self {
        case .world: "World"
        case .moments: "Moments"
        case .shop: "Shop"
        case .us: "Us"
        }
    }

    var symbol: String {
        switch self {
        case .world: "house.fill"
        case .moments: "photo.on.rectangle"
        case .shop: "bag"
        case .us: "heart"
        }
    }

    /// Dusk's bar: the chosen tab's symbol fills in, the rest stay outlined.
    func symbol(filled: Bool) -> String {
        switch self {
        case .world: filled ? "house.fill" : "house"
        case .moments: filled ? "photo.fill.on.rectangle.fill" : "photo.on.rectangle"
        case .shop: filled ? "bag.fill" : "bag"
        case .us: filled ? "heart.fill" : "heart"
        }
    }

    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// The middle of the tab's slot along the bar's row, as a fraction of the row: where the pill rests on it.
    var barCenter: Double { (Double(order) + 0.5) / Double(Self.allCases.count) }

    /// The tab whose slot holds `x` on a row of slots `width` wide, `x` from the row's leading edge; past the ends
    /// it is the first or last. Nil before the row has a width.
    static func at(_ x: CGFloat, across width: CGFloat) -> HomeTab? {
        guard width > 0 else { return nil }
        let index = Int((x / width * CGFloat(allCases.count)).rounded(.down))
        return allCases[min(max(index, 0), allCases.count - 1)]
    }
}

/// The lens over the tab bar while a finger holds it: its centre along the row of tabs, as a fraction of the row's
/// width, so a slot is `1 / count` wide whatever the bar's size.
nonisolated struct TabLens: Equatable, Sendable {
    let center: Double

    /// The middle of the first slot; the last one's is as far from the other end.
    static let end = 0.5 / Double(HomeTab.allCases.count)
    /// The farthest the lens goes past the middle of an end slot: a twenty-fourth of a slot. The lens is a quarter
    /// wider than a slot, so it overhangs the bar's end a little, as the system's does, and stays a few points clear of
    /// the "+" beside the bar.
    static let reach = end / 12
    /// How stiffly the lens resists a finger past the ends; UIKit's scroll views pull with the same 0.55.
    static let stiffness = 0.55

    /// Under the finger between the middles of the end slots; past them it follows on a rubber band.
    init(finger: Double) {
        let first = Self.end
        let last = 1 - Self.end
        if finger < first {
            center = first - Self.band(first - finger)
        } else if finger > last {
            center = last + Self.band(finger - last)
        } else {
            center = finger
        }
    }

    /// The tab whose slot holds the lens's centre: the one it settles on when the finger lifts.
    var tab: HomeTab { HomeTab.at(center, across: 1) ?? .world }

    /// How far the lens goes for a finger `overshoot` past the end; it nears `reach` and never passes it.
    private static func band(_ overshoot: Double) -> Double {
        reach * (1 - 1 / (overshoot * stiffness / reach + 1))
    }
}

/// The finger on the tab bar. While it holds the bar the selection is a lens under it; when it lifts, the lens settles
/// on the nearest tab. Only the bar reads the store, so a touch on it never runs Home's body.
nonisolated enum TabBarMachine: Machine {
    enum State: Equatable, Sendable {
        case idle
        case held(TabLens)

        var lens: TabLens? {
            switch self {
            case .idle: nil
            case .held(let lens): lens
            }
        }
    }

    /// `finger` is the touch along the row of tabs as a fraction of its width, below 0 or above 1 past the ends.
    enum Event: Equatable, Sendable {
        case pressed(finger: Double)
        case moved(finger: Double)
        case lifted
    }

    enum Output: Equatable, Sendable {}

    static func transition(_ state: State, _ event: Event) -> (State, [Output]) {
        switch (state, event) {
        case (.idle, .pressed(let finger)), (.held, .moved(let finger)):
            return (.held(TabLens(finger: finger)), [])
        // A second finger takes the lens where it lands.
        case (.held, .pressed(let finger)):
            return (.held(TabLens(finger: finger)), [])
        case (.held, .lifted):
            return (.idle, [])
        // A move after the lift, and the second end of a cancelled gesture (its state resetting, then its own end).
        case (.idle, .moved), (.idle, .lifted):
            return (state, [])
        }
    }
}
