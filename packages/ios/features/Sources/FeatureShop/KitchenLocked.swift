#if canImport(UIKit)
  import Design
  import KitchenInterface
  import SwiftUI
  import WidgetUI

  extension EnvironmentValues {
    /// The kitchen's Plus locks, as the server last said. Set once at Home, so the recipe book and
    /// the Shop's shelf read the same.
    @Entry public var kitchenGate = KitchenGate()
  }

  /// A kitchen recipe or appliance whose locked page is up.
  public enum KitchenLocked: Hashable, Identifiable, Sendable {
    case recipe(Recipe)
    case appliance(Appliance)

    public var id: Self { self }

    var title: String {
      switch self {
      case .recipe(let recipe): recipe.title
      case .appliance(let appliance): appliance.title
      }
    }

    /// What the locked page says: it comes with Plus, for both of them. Calm, no countdown.
    var line: String {
      switch self {
      case .recipe(let recipe):
        "\(recipe.title) is part of Ourio Plus. With it you both cook every recipe in the book."
      case .appliance(let appliance):
        "The \(appliance.title.lowercased()) comes with Ourio Plus, for both of your kitchens."
      }
    }

    var picture: String {
      switch self {
      case .recipe(let recipe): "Kitchen_dish-\(recipe.rawValue)"
      case .appliance(let appliance): "Kitchen_\(appliance.rawValue)"
      }
    }

    var identifier: String {
      switch self {
      case .recipe(let recipe): "kitchenPlus-recipe-\(recipe.rawValue)"
      case .appliance(let appliance): "kitchenPlus-\(appliance.rawValue)"
      }
    }
  }

  /// A kitchen recipe or appliance that is part of Ourio Plus, for a pair without it: what Plus
  /// adds, then "See Ourio Plus" and "Not now", as a locked game's page. No blur, no price.
  public struct KitchenLockedSheet: View {
    let item: KitchenLocked
    let state: any ShopHost

    @Environment(PlusModel.self) private var plus: PlusModel?
    @Environment(\.dismiss) private var dismiss
    @State private var showsPlus = false

    public init(item: KitchenLocked, state: any ShopHost) {
      self.item = item
      self.state = state
    }

    public var body: some View {
      BilletSheet(item.title, size: .fit) {
        VStack(alignment: .leading, spacing: Space.section) {
          GameIntro(item.line) { picture }
          GroupedSection(header: "With Ourio Plus") {
            Row(
              "The whole kitchen", detail: "Every recipe and appliance that comes with Plus.",
              symbol: "frying.pan.fill", tint: .honey)
            Row(
              "A parcel every month",
              detail: "One thing to keep, from the Shop or the Plus collection.",
              symbol: "shippingbox.fill", tint: .honey)
            Row(
              "One of you pays", detail: "You both have it, on both phones.",
              symbol: "heart.fill", tint: .blushPink)
          }
        }
      } primary: {
        PrimaryButton("See Ourio Plus") { showsPlus = true }
          .accessibilityIdentifier("kitchenLockedPlus")
      } secondary: {
        SecondaryButton("Not now", style: .quiet) { dismiss() }
      }
      .sheet(isPresented: $showsPlus) {
        if let plus {
          PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .kitchen)
        }
      }
      .accessibilityIdentifier(item.identifier)
    }

    private var picture: some View {
      Group {
        if let image = Thumbnails.image(item.picture, maxPixels: Thumbnails.gridTilePixels) {
          Image(uiImage: image).resizable().scaledToFit()
        } else {
          Color.clear
        }
      }
    }
  }
#endif
