#if canImport(UIKit)
  import Design
  import SwiftUI
  import WidgetUI

  /// One grid: the pieces span the card in equal squares, the deal on the first as on a deal tile; under them the
  /// name and the price share a line, and the blurb runs the card's width beneath. Stacked at accessibility sizes.
  struct BundleCard: View {
    let state: any ShopHost
    let bundle: ShopBundle
    var open: (ShopItem) -> Void
    var openSet: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var items: [ShopItem] {
      bundle.itemIDs.compactMap { Catalog.item($0, cat: state.petName) }
    }
    private var quote: (price: Int, sum: Int)? {
      state.shop.offers.price(of: bundle, owned: state.shop.owned)
    }
    private var discount: String? {
      guard let quote, quote.sum > quote.price else { return nil }
      return "−\(Int(((1 - Double(quote.price) / Double(quote.sum)) * 100).rounded()))%"
    }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        pieces
        if dynamicTypeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: Space.s) {
            name
            blurb
            SetBuyButton(state: state, set: bundle)
          }
        } else {
          VStack(alignment: .leading, spacing: Space.xxs) {
            HStack(alignment: .center, spacing: Space.m) {
              name
              SetBuyButton(state: state, set: bundle).fixedSize()
            }
            blurb
          }
        }
      }
      .padding(CardMetrics.padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
      .perfFlattened()
    }

    private var name: some View {
      Button(action: openSet) {
        Text(bundle.name)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(.rect)
      }
      .buttonStyle(PressScaleStyle())
    }

    private var blurb: some View {
      Text(bundle.blurb)
        .font(.ourioCaption)
        .foregroundStyle(Ink.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var pieces: some View {
      HStack(spacing: Space.xs) {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
          if index > 0 {
            Image(systemName: "plus")
              .font(.ourioCaption.weight(.bold))
              .foregroundStyle(Ink.textTertiary)
              .accessibilityHidden(true)
          }
          piece(item, deal: index == 0 ? discount : nil)
        }
      }
      // The row is pictures: its "+" and the deal's tag stop growing where they would shrink and cover the art.
      .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A square as wide as its share of the row; an owned piece steps back, its check inside the corner.
    private func piece(_ item: ShopItem, deal: String?) -> some View {
      let owned = state.shop.owned.contains(item.id)
      return Button {
        open(item)
      } label: {
        RarityFrame(rarity: item.rarity) {
          if let image = Thumbnails.image(item.thumbnail, maxPixels: 256) {
            Image(uiImage: image).resizable().scaledToFit()
              .padding(Space.s)
              .opacity(owned ? 0.6 : 1)
          }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(alignment: .topLeading) {
          if let deal { Chip(deal, style: .honey).padding(Radius.inner) }
        }
        .overlay(alignment: .bottomTrailing) {
          if owned { OwnedCheck().padding(Radius.inner) }
        }
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityLabel(item.name + (owned ? ", owned" : ""))
    }
  }
#endif
