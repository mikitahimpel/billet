import Foundation

/// How many tiles a lane holds to a line so the whole board fits the sheet without a scroll: a
/// scroll would take a card's drag for itself. More cards in a lane, a smaller phone or a larger
/// text size all mean more, smaller tiles to a line.
public struct TierBoardFit: Equatable, Sendable {
  /// The width a lane's tiles share.
  public var gridWidth: Double
  /// The height the board may take.
  public var room: Double
  /// Everything on the board that isn't a line of tiles: the lanes' padding, the gaps between
  /// lanes, the tray's caption.
  public var overhead: Double
  public var spacing: Double
  /// A tile's width over its height.
  public var aspect: Double

  public init(gridWidth: Double, room: Double, overhead: Double, spacing: Double, aspect: Double) {
    self.gridWidth = gridWidth
    self.room = room
    self.overhead = overhead
    self.spacing = spacing
    self.aspect = aspect
  }

  /// Four keep the emoji large and the word readable on an SE; past seven a word no longer fits.
  public static let fewest = 4
  public static let most = 7

  /// The fewest tiles to a line that fit; the most when nothing fits.
  /// - Parameters:
  ///   - lanes: how many cards each lane holds; an empty lane still keeps one line.
  ///   - trayLine: whether the tray shows a line of tiles; once every card is placed it doesn't.
  public func columns(lanes: [Int], trayLine: Bool) -> Int {
    let fitting = (Self.fewest...Self.most).first {
      height(columns: $0, lanes: lanes, trayLine: trayLine) <= room
    }
    return fitting ?? Self.most
  }

  /// The board's height with `columns` tiles to a line.
  public func height(columns: Int, lanes: [Int], trayLine: Bool) -> Double {
    let laneLines = lanes.map { max(1, ($0 + columns - 1) / columns) }
    let lines = laneLines.reduce(0, +) + (trayLine ? 1 : 0)
    let gapsInsideLanes = laneLines.map { Double($0 - 1) * spacing }.reduce(0, +)
    return overhead + Double(lines) * tileHeight(columns: columns) + gapsInsideLanes
  }

  public func tileHeight(columns: Int) -> Double {
    let width = (gridWidth - Double(columns - 1) * spacing) / Double(columns)
    return width / aspect
  }
}
