#if canImport(UIKit)
  import Design
  import KitchenInterface
  import SwiftUI
  import WidgetUI

  /// One kitchen appliance the pair doesn't have, opened by a tap on it in the kitchen: what it
  /// cooks, its coin price, and Ourio Plus beside the price, which brings it. Nothing here opens by
  /// itself; the Plus sheet comes up only on a tap, at the place `kitchen` (docs/subscription.md).
  public struct ApplianceSheet: View {
    let appliance: Appliance
    let state: any ShopHost

    @Environment(PlusModel.self) private var plus: PlusModel?
    @Environment(\.dismiss) private var dismiss
    @State private var showsPlus = false

    public init(appliance: Appliance, state: any ShopHost) {
      self.appliance = appliance
      self.state = state
    }

    public var body: some View {
      BilletSheet(appliance.title, size: .fit) {
        VStack(alignment: .leading, spacing: Space.section) {
          GameIntro(appliance.blurb) { picture }
          GroupedSection(header: "It cooks") {
            ForEach(recipes, id: \.self) { recipe in
              Row(recipe.title) { EmptyView() }
            }
          }
        }
      } primary: {
        Design.PriceButton(
          appliance.price,
          label: "Buy the \(appliance.title.lowercased()), \(appliance.price) coins"
        ) {
          state.shop.buyAppliance(
            appliance.rawValue, title: appliance.title, price: appliance.price)
          dismiss()
        }
      } secondary: {
        // Beside the price, never instead of it, and only while Plus is offered to a pair without it.
        if let plus, !plus.hasPlus, plus.entry != .hidden {
          SecondaryButton("With Ourio Plus", style: .quiet) { showsPlus = true }
            .accessibilityHint("Shows what Ourio Plus adds")
            .accessibilityIdentifier("appliancePlus-\(appliance.rawValue)")
        }
      }
      .sheet(isPresented: $showsPlus) {
        if let plus {
          PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .kitchen)
        }
      }
      .accessibilityIdentifier("appliance-\(appliance.rawValue)")
    }

    private var recipes: [Recipe] { Recipe.book.filter { $0.needs.contains(appliance) } }

    private var picture: some View {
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
