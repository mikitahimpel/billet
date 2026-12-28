import Design
import FeatureKitchen
import KitchenInterface
import SwiftUI
import WidgetUI

/// The kitchen's sheet (docs/kitchen-cooking.md): dishes the partner sent, waiting under the cloche, then the recipe
/// book by what each needs. Choosing a dish or a recipe closes the sheet and opens the kitchen corner for it.
struct KitchenSheet: View {
    let state: HomeState
    /// What the corner opens for, once the sheet is down.
    let visit: (KitchenVisit) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosen: KitchenVisit?
    // The dishes' pictures, square, growing with the text: a waiting dish, a recipe card's, a sent one's.
    @ScaledMetric(relativeTo: .headline) private var dishSide: CGFloat = 72
    @ScaledMetric(relativeTo: .headline) private var recipeSide: CGFloat = 96
    @ScaledMetric(relativeTo: .callout) private var sentSide: CGFloat = 44

    /// Nil without a partner: a dish can then only be kept.
    private var partner: String? {
        state.profile.couple.catPair == nil ? nil : state.partnerWords.sentenceStart
    }
    private var owned: Set<Appliance> { state.ownedAppliances }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Space.m, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        BilletSheet("Kitchen", subtitle: partner.map { "Cook something for \($0)" } ?? "Cook something") {
            VStack(alignment: .leading, spacing: Space.section) {
                if !state.kitchen.waiting.isEmpty { waiting }
                book
                if !state.kitchen.mine.isEmpty { sent }
            }
        }
        .haptic(.selection, trigger: chosen)
        .onAppear { state.kitchen.refresh() }
    }

    // MARK: Waiting

    private var waiting: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("On the table for you")
            ForEach(state.kitchen.waiting, id: \.n) { served in
                Button { choose(.taste(served.dish, n: served.n, from: partner ?? "Your partner")) } label: {
                    HStack(spacing: Space.m) {
                        picture(served.dish.recipe).frame(width: dishSide, height: dishSide)
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text("\(partner ?? "Your partner") made you \(served.dish.recipe.title.lowercased())")
                                .font(.ourioHeadline)
                                .foregroundStyle(Ink.text)
                                .multilineTextAlignment(.leading)
                            Text(stars(served.dish))
                                .font(.ourioCaption)
                                .foregroundStyle(Ink.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Ink.textTertiary)
                    }
                    .padding(CardMetrics.padding)
                    .cardSurface()
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityHint("Lifts the cloche")
                .accessibilityIdentifier("kitchenTaste-\(served.n)")
            }
        }
    }

    // MARK: Recipes

    private var book: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("Recipes")
            LazyVGrid(columns: columns, spacing: Space.m) {
                ForEach(Recipe.book, id: \.self) { recipe in card(recipe) }
            }
        }
    }

    private func card(_ recipe: Recipe) -> some View {
        let open = recipe.canCook(with: owned)
        return VStack(alignment: .leading, spacing: Space.s) {
            picture(recipe)
                .frame(height: recipeSide)
                .frame(maxWidth: .infinity)
                .opacity(open ? 1 : 0.55)
            Text(recipe.title)
                .font(.ourioHeadline)
                .foregroundStyle(Ink.text)
            Text(recipe.steps.map(\.technique.title).joined(separator: " · "))
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if open {
                PrimaryButton("Cook") { choose(.cook(recipe)) }
                    .accessibilityIdentifier("kitchenCook-\(recipe.rawValue)")
            } else {
                SecondaryButton(needs(recipe), symbol: "lock.fill") { openShop() }
                    .accessibilityHint("Opens the Shop's kitchen")
                .accessibilityIdentifier("kitchenLocked-\(recipe.rawValue)")
            }
        }
        .padding(CardMetrics.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .contain)
    }

    private func needs(_ recipe: Recipe) -> String {
        let missing = recipe.needs.subtracting(owned).sorted { $0.price < $1.price }
        return "Needs the " + missing.map { $0.title.lowercased() }.joined(separator: " and ")
    }

    // MARK: Sent

    private var sent: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            SectionHeader("You sent")
            ForEach(state.kitchen.mine, id: \.id) { served in
                HStack(spacing: Space.m) {
                    picture(served.dish.recipe).frame(width: sentSide, height: sentSide)
                    Text(served.dish.recipe.title)
                        .font(.ourioCallout)
                        .foregroundStyle(Ink.text)
                    Spacer(minLength: 0)
                    Text(reaction(served))
                        .font(.ourioCaption)
                        .foregroundStyle(Ink.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func reaction(_ served: TableMachine.Served) -> String {
        guard served.n > 0 else { return "Sending…" }
        guard let reaction = served.reaction else { return "Not tasted yet" }
        return "\(partner ?? "Your partner"): \(reaction.title)"
    }

    // MARK: Parts

    private func picture(_ recipe: Recipe) -> some View {
        Group {
            if let image = Thumbnails.image("Kitchen_dish-\(recipe.rawValue)", maxPixels: Thumbnails.gridTilePixels) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .accessibilityHidden(true)
    }

    private func stars(_ dish: Dish) -> String {
        let stars = String(repeating: "★", count: dish.stars) + String(repeating: "☆", count: 3 - dish.stars)
        return dish.burnt ? "\(stars) · a little burnt" : stars
    }

    private func choose(_ visit: KitchenVisit) {
        chosen = visit
        dismiss()
        self.visit(visit)
    }

    private func openShop() {
        dismiss()
        state.shopCategory = .kitchen
        state.tab = .shop
    }
}
