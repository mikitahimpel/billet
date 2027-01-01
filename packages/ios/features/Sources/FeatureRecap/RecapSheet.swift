#if canImport(UIKit)
  import Design
  import RecapInterface
  import SwiftUI
  import Wire

  /// The week's counts for the two of you, then what Plus noticed. Without Plus a card says what
  /// the lines are about; no blurred or hidden text stands in for them. With Plus closed to this
  /// phone there is no card at all. `plusSheet` is the app's Plus sheet, opened only by a tap.
  public struct RecapSheet: View {
    let model: RecapModel
    let cat: String
    let gameTitle: (String) -> String?
    let plusSheet: () -> AnyView
    @State private var showsPlus = false

    public init(
      model: RecapModel, cat: String, gameTitle: @escaping (String) -> String?,
      plusSheet: @escaping () -> AnyView
    ) {
      self.model = model
      self.cat = cat
      self.gameTitle = gameTitle
      self.plusSheet = plusSheet
    }

    public var body: some View {
      BilletSheet(RecapCopy.title, subtitle: subtitle) {
        content
      }
      .onAppear { model.opened() }
      .sheet(isPresented: $showsPlus, onDismiss: { model.send(.appeared) }, content: plusSheet)
    }

    private var subtitle: String? {
      model.state.shown.map { RecapCopy.weekRange($0.week) }
    }

    @ViewBuilder private var content: some View {
      if let shown = model.state.shown {
        VStack(alignment: .leading, spacing: Space.section) {
          counts(shown.counts)
          insights(shown.insights)
        }
      } else if model.state == .failed {
        ErrorState(RecapCopy.failed) { model.send(.appeared) }
      } else {
        Placeholder(.rows(4))
      }
    }

    private func counts(_ counts: RecapCounts) -> some View {
      GroupedSection(footer: RecapCopy.footer) {
        ForEach(RecapCopy.rows(counts, cat: cat)) { row in
          Row(row.title, symbol: row.symbol, tint: .sage) {
            Text("\(row.count)")
              .font(.ourioBody)
              .monospacedDigit()
              .foregroundStyle(Ink.textSecondary)
          }
        }
      }
    }

    @ViewBuilder private func insights(_ insights: RecapInsights) -> some View {
      switch insights {
      case .active(let lines) where !lines.isEmpty:
        // Rows in a grouped section like the counts above, so both cards share one inset and hairline.
        GroupedSection(header: RecapCopy.insightsHeader) {
          ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Row(
              RecapCopy.line(line, gameTitle: gameTitle), symbol: Self.symbol(line), tint: .sage)
          }
        }
      case .offered:
        ContentCard(RecapCopy.insightsHeader, subtitle: RecapCopy.offer) {
          SecondaryButton(RecapCopy.seePlus, fullWidth: false) { showsPlus = true }
        }
      case .active, .closed:
        EmptyView()
      }
    }

    private static func symbol(_ insight: RecapInsight) -> String {
      switch insight {
      case .busiestEvening: "moon.stars.fill"
      case .topGame: "gamecontroller.fill"
      case .mostNotes: "sparkles"
      case .noteKind: "pencil.and.scribble"
      }
    }
  }
#endif
