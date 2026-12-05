import Testing
import TiersInterface

struct TierBoardFitTests {
  /// An iPhone 17's board: four tiles to a line take about 100 points of height each.
  private func fit(room: Double, overhead: Double = 120) -> TierBoardFit {
    TierBoardFit(gridWidth: 310, room: room, overhead: overhead, spacing: 8, aspect: 0.82)
  }

  @Test func aRoomyBoardKeepsFourLargeTiles() {
    #expect(fit(room: 700).columns(lanes: [0, 0, 0, 0, 0], trayLine: true) == 4)
  }

  @Test func aFullLaneOnAShortSheetMakesTheTilesSmaller() {
    let lanes = [6, 2, 2, 1, 1]
    #expect(fit(room: 900).columns(lanes: lanes, trayLine: false) == 4)
    let short = fit(room: 600)
    let columns = short.columns(lanes: lanes, trayLine: false)
    #expect(columns > 4)
    #expect(short.height(columns: columns, lanes: lanes, trayLine: false) <= 600)
  }

  @Test func largerTextLeavesLessRoomAndMoreTilesToALine() {
    let lanes = [0, 0, 0, 0, 0]
    let regular = fit(room: 660).columns(lanes: lanes, trayLine: true)
    let large = fit(room: 660, overhead: 220).columns(lanes: lanes, trayLine: true)
    #expect(regular == 4)
    #expect(large > regular)
  }

  @Test func whenNothingFitsTheTilesStopShrinking() {
    #expect(fit(room: 100).columns(lanes: [12, 0, 0, 0, 0], trayLine: false) == TierBoardFit.most)
  }

  @Test func aLaneWrapsOnlyPastAFullLine() {
    let board = fit(room: 0, overhead: 0)
    let tile = board.tileHeight(columns: 4)
    #expect(board.height(columns: 4, lanes: [4], trayLine: false) == tile)
    #expect(board.height(columns: 4, lanes: [5], trayLine: false) == 2 * tile + 8)
  }
}
