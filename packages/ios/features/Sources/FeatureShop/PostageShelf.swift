#if canImport(UIKit)
  import Design
  import ShopInterface
  import SwiftUI

  /// The Shop's stamps and seals for notes, in the ink shelf's cards: the art, its name and its price as a
  /// label, or "Owned" once the pair unlocked it. A card opens its sheet, which holds the one honey buy, so a
  /// shelf of a dozen prices isn't a dozen honey buttons. A buy plays the purchase moment like an ink.
  struct PostageShelf: View {
    let state: any ShopHost

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var opened: NotePostage?

    private var columns: [GridItem] {
      Array(
        repeating: GridItem(.flexible(), spacing: Space.m, alignment: .top),
        count: typeSize.isAccessibilitySize ? 2 : 3)
    }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        shelf("Stamps", NotePostage.stamps)
        shelf("Seals", NotePostage.seals)
      }
      .sheet(item: $opened) { postage in
        PostageUnlockSheet(postage: postage, shop: state.shop) {
          // Short of coins the buy asks for Coins, which shows once this sheet has gone.
          opened = nil
          state.shop.buy(postage)
        }
      }
    }

    private func shelf(_ title: String, _ postage: [NotePostage]) -> some View {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader(title)
          .padding(.horizontal, Space.gutter)
        LazyVGrid(columns: columns, spacing: Space.m) {
          ForEach(postage) { card($0).id($0.id) }
        }
        .padding(.horizontal, Space.gutter)
      }
    }

    private func card(_ postage: NotePostage) -> some View {
      let owned = postage.isOwned(state.shop.owned)
      return Button {
        opened = postage
      } label: {
        face(postage, owned: owned)
      }
      .buttonStyle(PressScaleStyle())
      .disabled(owned)
      .accessibilityLabel(
        owned ? "\(postage.name), owned" : "\(postage.name), \(postage.price) coins"
      )
      .accessibilityHint(owned ? "" : "Opens it to unlock")
      .accessibilityIdentifier("shopPostage-\(postage.id)")
    }

    private func face(_ postage: NotePostage, owned: Bool) -> some View {
      VStack(spacing: Space.s) {
        PostageArtView(postage, size: 56)
          .frame(height: Size.button)
          .accessibilityHidden(true)
        // Two cards a row at the accessibility sizes leave no room for a bigger name than this.
        Text(postage.shortName)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        Group {
          if owned {
            Chip("Owned", symbol: "checkmark")
          } else {
            CoinPrice(price: postage.price)
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
          }
        }
        .frame(minHeight: Size.control)
      }
      .padding(CardMetrics.padding)
      .frame(maxWidth: .infinity)
      .cardSurface()
      .contentShape(.rect)
    }
  }
#endif
