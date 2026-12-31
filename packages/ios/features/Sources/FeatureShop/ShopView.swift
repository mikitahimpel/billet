#if canImport(UIKit)
  import Design
  import PetScene
  import SwiftUI
  import WidgetUI

  // MARK: - Shop

  /// Every price is in coins and every countdown ends at a real rotation.
  public struct ShopView: View {
    let state: any ShopHost

    public init(state: any ShopHost) { self.state = state }

    @State private var sheetItem: ShopItem?
    @State private var sheetSet: SetChoice?
    /// The ink the Shop was opened at, ringed on the Inks shelf for a moment.
    @State private var highlightedInk: String?
    @State private var scrolling = ShopScrolling()
    @State private var showsPlus = false
    @Environment(PlusModel.self) private var plus: PlusModel?

    public var body: some View {
      ScrollViewReader { reader in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: Space.section) {
            switch state.shopCategory {
            case .today:
              today
            case .inks:
              InkShelf(state: state, highlighted: highlightedInk)
            case .notes:
              PostageShelf(state: state)
            case .kitchen:
              if state.kitchenOn { KitchenShelf(state: state) }
            case .room:
              roomShelf
            }
          }
          .tabContentInsets()
        }
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, phase in
          if scrolling.isScrolling != phase.isScrolling {
            scrolling.isScrolling = phase.isScrolling
          }
        }
        .environment(scrolling)
        .tabScrollEdges()
        .onChange(of: state.shopFocus, initial: true) { _, focus in
          guard let focus else { return }
          switch focus {
          case .ink(let id):
            state.shopCategory = .inks
            Task {
              highlightedInk = id
              state.shopFocus = nil
              try? await Task.sleep(for: .seconds(3))
              withAnimation(.easeOut(duration: 0.4)) {
                if highlightedInk == id { highlightedInk = nil }
              }
            }
          case .item(let id):
            state.shopCategory = .today
            sheetItem = Catalog.item(id, cat: state.petName)
            state.shopFocus = nil
          }
        }
        .task {
          #if DEBUG
            // `-shopDelay 10` holds the sheets below until the app has settled after launch, for
            // recordings of a sheet arriving.
            if let delay = state.launchValue("shopDelay").flatMap(Double.init) {
              try? await Task.sleep(for: .seconds(delay))
            }
            // `-shopPlus YES` opens the Ourio Plus sheet, `-shopCoinsSheet YES` the Coins sheet.
            if state.launchValue("shopPlus") == "YES" { showsPlus = true }
            if state.launchValue("shopCoinsSheet") == "YES" { state.shop.askForCoins() }
            // `-shopShelf furniture` (a shelf's raw value) opens that shelf.
            if let shelf = state.launchValue("shopShelf").flatMap(ShopCategory.init(rawValue:)) {
              state.shopCategory = shelf
            }
            // `-shopItem tower` on launch opens that item's sheet, for screenshots.
            if let id = state.launchValue("shopItem") {
              sheetItem = Catalog.item(id, cat: state.petName)
            }
            // `-shopSet featured` (or a bundle's id) opens that set's sheet.
            if let id = state.launchValue("shopSet") {
              if id == "featured" {
                sheetSet = SetChoice(pieces: state.shop.offers.featured(on: .now))
              } else if let bundle = state.shop.offers.bundles.first(where: { $0.id == id }) {
                sheetSet = SetChoice(pieces: bundle)
              }
            }
            // `-shopSection bundles` (or deals, collections) on launch scrolls Today there, for screenshots.
            guard let section = state.launchValue("shopSection") else { return }
            try? await Task.sleep(for: .milliseconds(300))
            reader.scrollTo(section, anchor: .top)
          #endif
        }
      }
      .task(id: state.shopCategory) {
        // The cards draw their art at 512 px: the first rows of the open shelf are decoded now, off the main
        // thread, so the first scroll doesn't stop for each picture. The rest decode as they come into view.
        guard state.shopCategory == .room else { return }
        let names = Catalog.items(cat: state.petName).prefix(12).map(\.thumbnail)
        await Thumbnails.prefetch(Array(names), maxPixels: 512)
      }
      .onAppear { state.shop.opened() }
      .sheet(item: $sheetItem) { item in
        ItemSheet(item: item, state: state)
      }
      .sheet(item: $sheetSet) { choice in
        SetSheet(state: state, pieces: choice.pieces)
      }
    }

    // MARK: Today

    @ViewBuilder private var today: some View {
      let now = Date.now
      if let plus, plus.entry != .hidden {
        GroupedSection {
          PlusRow(entry: plus.entry) { showsPlus = true }
        }
        .padding(.horizontal, Space.gutter)
        .sheet(isPresented: $showsPlus) {
          PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .shop)
        }
      }
      FeaturedCard(state: state, offer: state.shop.offers.featured(on: now)) {
        sheetSet = SetChoice(pieces: $0)
      }
      .padding(.horizontal, Space.gutter)
      .shopAppear()

      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader("Daily deals", symbol: "tag.fill", tint: ShopInk.coral) {
          // Deals change at the couple's local midnight, the same for both of them.
          Label {
            Text(timerInterval: now...state.shop.offers.nextDay(after: now), countsDown: true)
              .monospacedDigit()
          } icon: {
            Image(systemName: "clock")
          }
          .accessibilityLabel("New deals at midnight")
        }
        .padding(.horizontal, Space.gutter)
        dealsRow(
          state.shop.offers.deals(on: now).compactMap {
            Catalog.item($0.itemID, cat: state.petName)
          })
      }
      .id("deals")

      DailyGiftCard(state: state)
        .padding(.horizontal, Space.gutter)
        .shopAppear()

      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader("Bundles", symbol: "shippingbox.fill", tint: ShopInk.plum) {
          Text("Less than one by one")
        }
        ForEach(state.shop.offers.bundles, id: \.id) { bundle in
          BundleCard(state: state, bundle: bundle, open: { sheetItem = $0 }) {
            sheetSet = SetChoice(pieces: bundle)
          }
          .shopAppear()
        }
      }
      .padding(.horizontal, Space.gutter)
      .id("bundles")

      VStack(alignment: .leading, spacing: Space.m) {
        SectionHeader("Collections", symbol: "square.grid.2x2.fill", tint: ShopInk.teal) {
          Text("A bonus for each full set")
        }
        ForEach(Catalog.collections(cat: state.petName)) { collection in
          CollectionCard(state: state, collection: collection) { sheetItem = $0 }
        }
      }
      .padding(.horizontal, Space.gutter)
      .id("collections")

      Text(
        "Earn coins by answering together, keeping your streak, opening the daily gift and completing collections."
      )
      .font(.ourioCaption)
      .foregroundStyle(Ink.textSecondary)
      .padding(.horizontal, Space.gutter)
    }

    /// The day's deals side by side in one row that scrolls sideways, each tile as wide as a grid tile on an iPhone.
    private func dealsRow(_ items: [ShopItem]) -> some View {
      ScrollView(.horizontal) {
        HStack(alignment: .top, spacing: Space.m) {
          ForEach(items) { item in
            ShopItemCard(item: item, state: state) { sheetItem = item }
              .modifier(DealWidth())
          }
        }
        .padding(.horizontal, Space.gutter)
      }
      .scrollIndicators(.hidden)
      // The tiles' shadows reach past the row's own height.
      .scrollClipDisabled()
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    /// Every room piece on one shelf, a section for each kind.
    private var roomShelf: some View {
      ForEach(PieceKind.allCases, id: \.self) { kind in
        VStack(alignment: .leading, spacing: Space.item) {
          SectionHeader(kind.title(cat: state.petName))
          grid(Catalog.items(of: kind, cat: state.petName))
        }
        .padding(.horizontal, Space.gutter)
      }
    }

    private func grid(_ items: [ShopItem]) -> some View {
      ItemGrid {
        ForEach(items) { item in
          ShopItemCard(item: item, state: state) { sheetItem = item }
            .shopAppear()
        }
      }
    }

    /// Decodes the art Today shows first, the featured set and the deals, off the main thread, so the first visit to
    /// the Shop doesn't decode it in front of the tap.
    public static func prewarm(_ offers: ShopOffers, now: Date = .now) async {
      let featured = offers.featured(on: now).itemIDs.compactMap {
        Catalog.item($0, cat: offers.cat)
      }.map(\.thumbnail)
      let deals = offers.deals(on: now).compactMap {
        Catalog.item($0.itemID, cat: offers.cat)?.thumbnail
      }
      await Thumbnails.prefetchTrimmed(featured)
      await Thumbnails.prefetch(deals, maxPixels: 512)
    }

  }

  /// The Shop's shelves as chips in the header's slot under its controls. They scroll sideways to
  /// the screen's edges, resting on the gutter, so a shelf past the screen is half seen at its edge,
  /// never cut off inside a bar; the chosen one is brought into view.
  public struct ShopChips: View {
    let state: any ShopHost

    public init(state: any ShopHost) { self.state = state }

    public var body: some View {
      let shelves = ShopCategory.shown(kitchen: state.kitchenOn)
      ScrollViewReader { reader in
        ChipRow {
          ForEach(shelves) { shelf in
            FilterChip(
              shelf.title(cat: state.petName), symbol: shelf.symbol,
              isSelected: shelf == state.shopCategory
            ) {
              state.shopCategory = shelf
            }
            .accessibilityIdentifier("shopShelf.\(shelf.rawValue)")
            .id(shelf)
          }
        }
        .onChange(of: state.shopCategory, initial: true) { _, shelf in
          withAnimation(Motion.spring(0.3)) { reader.scrollTo(shelf, anchor: .center) }
        }
      }
      .haptic(.selection, trigger: state.shopCategory)
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Shop shelves")
    }
  }
#endif
