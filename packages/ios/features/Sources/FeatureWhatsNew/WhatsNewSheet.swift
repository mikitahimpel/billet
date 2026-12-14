import Design
import SwiftUI
import WhatsNewInterface

/// The sheet after an update. Continue is the one way on; the bar's close and a swipe down close it
/// too. Continue confirms by itself (`PrimaryButton`); `close` hears every way it goes.
public struct WhatsNewSheet<Art: View>: View {
  let release: WhatsNewRelease
  let art: Art
  let close: () -> Void

  public init(
    release: WhatsNewRelease, close: @escaping () -> Void, @ViewBuilder art: () -> Art
  ) {
    self.release = release
    self.close = close
    self.art = art()
  }

  public var body: some View {
    BilletSheet(WhatsNewCopy.barTitle, size: .fit, alignment: .center) {
      WhatsNewList(release: release) { art }
    } primary: {
      PrimaryButton(WhatsNewCopy.continueTitle, action: close)
        .accessibilityIdentifier("whats-new-continue")
    }
    .accessibilityIdentifier("whats-new-sheet")
  }
}

/// Settings' What's new: the same list, pushed.
public struct WhatsNewPage<Art: View>: View {
  let release: WhatsNewRelease
  let art: Art

  public init(release: WhatsNewRelease, @ViewBuilder art: () -> Art) {
    self.release = release
    self.art = art()
  }

  public var body: some View {
    Page {
      WhatsNewList(release: release) { art }
    }
    .navigationTitle(WhatsNewCopy.barTitle)
    #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
    #endif
  }
}

#if DEBUG
  #Preview("Sheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
      WhatsNewSheet(release: WhatsNewCatalog.releases[0], close: {}) {
        RowIcon(symbol: "pawprint.fill", size: EmptyStateArt.size, style: .clay)
      }
    }
  }

  #Preview("Page") {
    NavigationStack {
      WhatsNewPage(release: WhatsNewCatalog.releases[0]) {
        RowIcon(symbol: "pawprint.fill", size: EmptyStateArt.size, style: .clay)
      }
    }
  }
#endif
