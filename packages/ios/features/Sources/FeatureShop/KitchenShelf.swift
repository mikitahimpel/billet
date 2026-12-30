#if canImport(UIKit)
  import Design
  import KitchenInterface
  import ShopInterface
  import SwiftUI
  import WidgetUI

  /// The Shop's kitchen appliances (docs/kitchen-cooking.md): each one's picture, name, what it
  /// lets the pair cook, and the price pill with "Free with Ourio Plus" under it; "In your kitchen"
  /// once bought, and "With Ourio Plus" while Plus brings it. One partner's buy is both partners'.
  struct KitchenShelf: View {
    let state: any ShopHost
    /// The appliance's picture, square; it grows with the text.
    @ScaledMetric(relativeTo: .headline) private var pictureSide: CGFloat = 88
    @Environment(\.kitchenGate) private var gate
    @Environment(PlusModel.self) private var plus: PlusModel?
    @State private var showsPlus = false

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
              Chip("With Ourio Plus", symbol: "checkmark")
            case .buy:
              VStack(alignment: .leading, spacing: Space.xs) {
                Design.PriceButton(
                  appliance.price,
                  label: "Buy the \(appliance.title.lowercased()), \(appliance.price) coins"
                ) {
                  state.shop.buyAppliance(
                    appliance.rawValue, title: appliance.title, price: appliance.price)
                }
                if plus != nil {
                  Button("Free with Ourio Plus") { showsPlus = true }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityHint("Shows what Ourio Plus adds")
                    .accessibilityIdentifier("shopAppliancePlus-\(appliance.rawValue)")
                }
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
