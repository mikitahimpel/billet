#if canImport(UIKit)
  import Design
  import KitchenInterface
  import ShopInterface
  import SwiftUI
  import WidgetUI

  /// The Shop's kitchen appliances (docs/kitchen-cooking.md): each one's picture, name, what it
  /// lets the pair cook, and the price pill with "With Ourio Plus" beside it; "In your kitchen"
  /// once bought, and "Included in Plus" while Plus brings it. One partner's buy is both partners'.
  struct KitchenShelf: View {
    let state: any ShopHost
    /// The appliance's picture, square; it grows with the text.
    @ScaledMetric(relativeTo: .headline) private var pictureSide: CGFloat = 88
    @Environment(\.kitchenGate) private var gate
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var showsPlus = false
    @State private var shortTaps = 0

    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader("For the kitchen")
          .padding(.horizontal, Space.l)
        VStack(spacing: Space.m) {
          ForEach(Appliance.allCases, id: \.self) { card($0) }
        }
        .padding(.horizontal, Space.l)
      }
      .sheet(isPresented: $showsPlus) {
        if let plus {
          PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .kitchen)
        }
      }
    }

    /// The coin price, and Plus beside it: never instead of it, and its sheet only on a tap.
    @ViewBuilder private func buy(_ appliance: Appliance) -> some View {
      let face = ShopPriceFace(price: appliance.price, coins: state.shop.balance, owned: false)
      TileButton(face.tileFace, name: "The \(appliance.title.lowercased())") {
        switch face.tap {
        case .askForCoins(let missing):
          shortTaps += 1
          // Straight to Coins, finishing the buy once they're there: a refused order says nothing.
          state.shop.askForCoins(
            missing: missing,
            then: ShopModel.applianceOrder(
              appliance.rawValue, title: appliance.title, price: appliance.price))
        case .buy:
          state.shop.buyAppliance(
            appliance.rawValue, title: appliance.title, price: appliance.price)
        case .place, .none:
          break
        }
      }
      .haptic(.wrong, trigger: shortTaps)
      // Only while Plus is offered and the pair has none (docs/subscription.md).
      if let plus, !plus.hasPlus, plus.entry != .hidden {
        Button("With Ourio Plus") { showsPlus = true }
          .buttonStyle(QuietButtonStyle())
          .lineLimit(1)
          .accessibilityHint("Shows what Ourio Plus adds")
          .accessibilityIdentifier("shopAppliancePlus-\(appliance.rawValue)")
      }
    }

    private func card(_ appliance: Appliance) -> some View {
      let owned = state.shop.owned.contains(ShopOrder.applianceID(appliance.rawValue))
      let offer = ApplianceCard(appliance, owned: owned, gate: gate)
      return HStack(spacing: Space.m) {
        picture(appliance)
          .frame(width: pictureSide, height: pictureSide)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Space.xs) {
          Text(appliance.title)
            .font(.ourioHeadline)
            .foregroundStyle(Ink.text)
          Text(appliance.blurb)
            .font(.ourioCaption)
            .foregroundStyle(Ink.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
          Group {
            switch offer {
            case .owned:
              Chip("In your kitchen", symbol: "checkmark")
            case .plus:
              Chip("Included in Plus", symbol: "checkmark")
            case .buy:
              // Beside the price while both fit, under it on a small phone or at large text.
              ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s) { buy(appliance) }
                VStack(alignment: .leading, spacing: Space.xs) { buy(appliance) }
              }
            }
          }
          .frame(minHeight: Size.control)
        }
        Spacer(minLength: 0)
      }
      .padding(CardMetrics.padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
      .accessibilityElement(children: .contain)
      .accessibilityLabel(appliance.title)
      .accessibilityIdentifier("shopAppliance-\(appliance.rawValue)")
    }

    private func picture(_ appliance: Appliance) -> some View {
      Group {
        if let image = Thumbnails.image(
          "Kitchen_\(appliance.rawValue)", maxPixels: Thumbnails.gridTilePixels)
        {
          Image(uiImage: image).resizable().scaledToFit()
        } else {
          Color.clear
        }
      }
    }
  }
#endif
