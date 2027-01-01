#if canImport(UIKit)
  import Design
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import SwiftUI
  import UsInterface

  struct ListRow: View {
    let list: UsList

    var body: some View {
      Row(list.title, symbol: list.icon.symbol, tint: list.icon.tint.color) {
        Text(counts)
          .font(.ourioBody.monospacedDigit())
          .foregroundStyle(Ink.textSecondary)
        RowChevron()
      }
    }

    /// The same counts as the list's own sheet: Places to go counts each country and loose place
    /// once, as its rows do, not every item under them.
    private var counts: String {
      let (open, done) = tally
      if list.kind.isChecklist || done == 0 { return "\(open)" }
      return "\(open) · \(done) ✓"
    }

    private var tally: (open: Int, done: Int) {
      guard list.kind == .travel else { return (list.open.count, list.finished.count) }
      let rows = PlaceRow.rows(of: list)
      return (rows.want.count, rows.been.count)
    }
  }
#endif
