#if canImport(UIKit)
  import Design
  import Payments
  import ShopInterface
  import SwiftUI
  import WidgetUI
  import Wire

  /// Where Plus's legal and Apple's account pages are; the app has no cancel or refund flow of its own.
  public enum PlusLinks {
    static let terms = URL(string: "https://ourio.app/terms/")!
    static let privacy = URL(string: "https://ourio.app/privacy/")!
    public static let manage = URL(string: "https://apps.apple.com/account/subscriptions")!
    static let refund = URL(string: "https://reportaproblem.apple.com")!
  }

  /// The one row in the Shop and in Settings. Nothing about money: the price is only in the sheet.
  public struct PlusRow: View {
    let entry: PlusEntry
    let open: () -> Void

    public init(entry: PlusEntry, open: @escaping () -> Void) {
      self.entry = entry
      self.open = open
    }

    public var body: some View {
      if let line {
        Button(action: open) {
          Row(line.title, detail: line.detail, symbol: "shippingbox.fill", tint: .honey) {
            RowChevron()
          }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("plusRow")
      }
    }

    private var line: (title: String, detail: String)? {
      switch entry {
      case .hidden: nil
      case .offer: ("Ourio Plus", "A parcel every month")
      case .parcels(1): ("A parcel is here", "Choose something together")
      case .parcels(let count): ("\(count) parcels are here", "Choose something together")
      case .has: ("Ourio Plus", "On for the two of you")
      }
    }
  }

  /// Shown once for each ``PlusInvite``, while nothing from the partner waits; it never opens the
  /// sheet by itself.
  public struct PlusWelcomeCard: View {
    let invite: PlusInvite
    let open: () -> Void
    let dismiss: () -> Void

    public init(
      invite: PlusInvite, open: @escaping () -> Void, dismiss: @escaping () -> Void
    ) {
      self.invite = invite
      self.open = open
      self.dismiss = dismiss
    }

    public var body: some View {
      Card {
        VStack(alignment: .leading, spacing: Space.m) {
          HStack(alignment: .top, spacing: Space.m) {
            SymbolBadge(symbol: "shippingbox.fill", tint: .honey)
            VStack(alignment: .leading, spacing: Space.xs) {
              Text(invite.title)
                .font(.ourioHeadline)
                .foregroundStyle(Ink.text)
              Text(invite.text)
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
              Image(systemName: "xmark")
                .font(.ourioCallout.weight(.semibold))
                .foregroundStyle(Ink.textSecondary)
                .frame(minWidth: Size.control, minHeight: Size.control)
                .contentShape(.rect)
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("plusWelcomeClose")
          }
          SecondaryButton("Have a look", action: open)
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("plusWelcome")
    }
  }

  /// Ourio Plus: what it is and its price for a pair without it, the parcels for a pair with it.
  extension PlusSheet {
    /// Decodes the sheet's pictures off the main thread, for a caller that draws it at once, such as
    /// a snapshot; on screen each picture decodes as it comes in.
    public static func prewarm(petName: String) async {
      let pieces = PlusCollection.pieces(cat: petName)
      await Thumbnails.prefetch(
        PlusHero.pieces + pieces.map { "Item_\($0.first.id)" }, maxPixels: PlusArt.tilePixels)
    }
  }

  extension ParcelChooser {
    /// What `PlusSheet.prewarm` does for the chooser's grid and its colour swatches.
    public static func prewarm(shop: ShopModel, petName: String, accessibility: Bool) async {
      let pixels = accessibility ? Thumbnails.wideTilePixels : Thumbnails.gridTilePixels
      let pieces = PlusCollection.pieces(cat: petName)
      let items = ParcelChoices.items(owned: shop.owned, cat: petName)
      // Bottom of the grid first: the cache holds a few large tiles, and the last decoded stay, so
      // the top of the sheet, which shows first, is what it keeps.
      await Thumbnails.prefetch(
        pieces.flatMap { $0.colours.map { "Item_\($0.id)" } }, maxPixels: ColourPicker.swatchPixels)
      await Thumbnails.prefetch(
        (pieces.map { "Item_\($0.first.id)" } + items.map(\.thumbnail)).reversed(),
        maxPixels: pixels)
    }
  }

  private enum PlusArt {
    /// The hero's pieces and the collection's tiles are at most 72 pt wide at 3x.
    static let tilePixels = 256
  }

  public struct PlusSheet: View {
    let model: PlusModel
    let shop: ShopModel
    let petName: String
    /// The cat's coat avatar, as the Shop shows it.
    let avatar: String
    let placement: PlusPlacement
    /// The couple quiz is open to this pair, so its reading is listed among what Plus gives.
    let listsReading: Bool
    /// The chest "Play together" is on for this pair, so its games are listed too.
    let listsGames: Bool
    @State private var choosing = false

    public init(
      model: PlusModel, shop: ShopModel, petName: String, avatar: String,
      placement: PlusPlacement, listsReading: Bool = false, listsGames: Bool = false
    ) {
      self.model = model
      self.shop = shop
      self.petName = petName
      self.avatar = avatar
      self.placement = placement
      self.listsReading = listsReading
      self.listsGames = listsGames
    }

    private var perks: PlusPerks {
      PlusPerks(petName: petName, listsReading: listsReading, listsGames: listsGames)
    }

    public var body: some View {
      BilletSheet("Ourio Plus", size: .large) {
        VStack(alignment: .leading, spacing: Space.section) {
          switch model.state {
          case .idle, .loading:
            LoadingState()
          case .notOffered:
            EmptyState(
              symbol: "shippingbox", title: "Not here yet",
              text: "Ourio Plus isn't offered on this account.")
          case .unavailable:
            ErrorState("Couldn't reach Ourio", text: "Nothing was charged.") {
              model.send(PlusMachine.Event.retryTapped)
            }
          case .offered(let shelf), .buying(let shelf), .waiting(let shelf), .delivering(let shelf),
            .restoring(let shelf):
            PlusHero(
              avatar: avatar, title: "A parcel every month, for the two of you.",
              text: "Choose one thing to keep each month, from the Shop or the Plus collection.")
            parcels(shelf.plus)
            perks
            CollectionShelf(petName: petName, owned: shop.owned)
            OfferView(model: model, shelf: shelf)
          case .mine(let plus):
            PlusHero(avatar: avatar, title: HasPlus.headline(plus, mine: true, petName: petName))
            parcels(plus)
            HasPlus(plus: plus, mine: true)
            CollectionShelf(petName: petName, owned: shop.owned)
            perks
            ManageLinks(trial: plus.state.isTrial)
          case .partners(let plus):
            PlusHero(avatar: avatar, title: HasPlus.headline(plus, mine: false, petName: petName))
            parcels(plus)
            HasPlus(plus: plus, mine: false)
            CollectionShelf(petName: petName, owned: shop.owned)
            perks
          }
        }
      } primary: {
        if let shelf, let offer = shelf.selected {
          SubscribeButton(model: model, offer: offer)
        } else if model.state.isLoading {
          // The button's place from the sheet's first frame, so the sheet and its action arrive
          // together and the price only fills in.
          Button("Subscribe") {}
            .buttonStyle(PrimaryButtonStyle())
            .disabled(true)
            .loadingPlaceholder()
        }
      } secondary: {
        if let shelf, let status = OfferView.status(model.state, shelf: shelf) {
          Text(status)
            .font(.ourioCallout)
            .foregroundStyle(Ink.text)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("plusStatus")
        }
      }
      .accessibilityIdentifier("plusSheet")
      .onAppear { model.shown(from: placement) }
      .onDisappear { model.closed(from: placement) }
      .sheet(
        isPresented: Binding(
          get: { choosing && model.parcel != .closed },
          set: { if !$0 { choosing = false } })
      ) {
        ParcelChooser(model: model, shop: shop, petName: petName)
      }
    }

    /// The plans on sale while the sheet offers Plus; nil once the pair has it or nothing is offered.
    private var shelf: PlusMachine.Shelf? {
      switch model.state {
      case .offered(let shelf), .buying(let shelf), .waiting(let shelf), .delivering(let shelf),
        .restoring(let shelf):
        shelf.offers.isEmpty ? nil : shelf
      case .idle, .loading, .notOffered, .unavailable, .mine, .partners: nil
      }
    }

    @ViewBuilder private func parcels(_ plus: PlusResponse) -> some View {
      if let first = plus.parcels.first {
        Card {
          VStack(alignment: .leading, spacing: Space.m) {
            CardHeader(
              plus.parcels.count == 1
                ? "A parcel is here" : "\(plus.parcels.count) parcels are here",
              detail: "Choose any one thing to keep, from the Shop or the Plus collection.",
              symbol: "shippingbox.fill", tint: .honey, opens: false)
            PrimaryButton("Open the parcel") {
              model.send(ParcelMachine.Event.parcelTapped(first))
              choosing = true
            }
            .accessibilityIdentifier("openParcel")
          }
        }
      }
    }
  }

  /// The top of the sheet: the cat between two pieces of the collection, and what Plus is.
  private struct PlusHero: View {
    let avatar: String
    let title: String
    var text: String?

    /// The two pieces either side of the cat.
    static let pieces = ["Item_recordplayer", "Item_beanbag-sage"]

    var body: some View {
      Card(warm: true) {
        VStack(spacing: Space.m) {
          // The art grows with the text only so far: past that the three pictures would be wider
          // than the card, while the words go on growing.
          PlusHeroArt(avatar: avatar)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
          VStack(spacing: Space.xs) {
            Text(title)
              .font(.ourioTitle)
              .foregroundStyle(Ink.text)
            if let text {
              Text(text)
                .font(.ourioCallout)
                .foregroundStyle(Ink.textSecondary)
            }
          }
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity)
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  /// The cat between two Plus pieces, at the top of the hero.
  private struct PlusHeroArt: View {
    let avatar: String
    @ScaledMetric(relativeTo: .largeTitle) private var catSide: CGFloat = 84
    @ScaledMetric(relativeTo: .largeTitle) private var pieceSide: CGFloat = 72

    var body: some View {
      HStack(alignment: .bottom, spacing: Space.s) {
        piece(PlusHero.pieces[0])
        cat
        piece(PlusHero.pieces[1])
      }
    }

    private var cat: some View {
      Group {
        if let image = UIImage(named: avatar) {
          Image(uiImage: image).resizable().scaledToFill()
        } else {
          Image(systemName: "cat.fill")
            .ourioScaledFont(size: 40, relativeTo: .largeTitle)
            .foregroundStyle(Color.honey)
        }
      }
      .frame(width: catSide, height: catSide)
      .clipShape(.circle)
    }

    private func piece(_ name: String) -> some View {
      CachedThumbnail(name: name, maxPixels: PlusArt.tilePixels)
        .frame(width: pieceSide, height: pieceSide)
    }
  }

  /// What Plus gives, in the order a pair would care.
  private struct PlusPerks: View {
    let petName: String
    let listsReading: Bool
    let listsGames: Bool

    var body: some View {
      VStack(alignment: .leading, spacing: Space.item) {
        SectionHeader("What Plus gives")
        perks
      }
    }

    private var perks: some View {
      GroupedSection {
        if listsGames {
          Row(
            "Every game in Play together",
            detail: "As often as you like, and every new case of the mystery.",
            symbol: "dice.fill", tint: .honey)
        }
        if listsReading {
          Row(
            "The reading of your couple quiz",
            detail:
              "Themes, where your answers differ, something to talk about and an idea to try.",
            symbol: "text.bubble.fill", tint: .sage)
        }
        Row(
          "A parcel every month",
          detail: "Any one Shop piece up to the Armchair, an ink, a stamp, or a collection piece.",
          symbol: "shippingbox.fill", tint: .honey)
        Row(
          "The Plus collection",
          detail: "Pieces only parcels bring, some in more than one colour.",
          symbol: "sparkles", tint: .blushPink)
        Row(
          "Room for more",
          detail: PlusPerkCopy.roomLine,
          symbol: "square.grid.3x3.fill", tint: .sage)
        Row(
          "One of you pays", detail: "You both have it, on both phones.",
          symbol: "heart.fill", tint: .blushPink)
        Row(
          "Nothing is taken back",
          detail: "If you stop, everything you chose or placed stays where it is.",
          symbol: "infinity", tint: .sage)
      }
    }
  }

  /// The collection's pieces side by side, each with its colours; the pair's own marked.
  private struct CollectionShelf: View {
    let petName: String
    let owned: Set<String>
    @ScaledMetric(relativeTo: .title) private var artSide: CGFloat = 96

    var body: some View {
      VStack(alignment: .leading, spacing: Space.item) {
        SectionHeader("The Plus collection")
        ScrollView(.horizontal) {
          HStack(alignment: .top, spacing: Space.m) {
            ForEach(PlusCollection.pieces(cat: petName)) { piece in
              tile(piece)
            }
          }
          .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .ourioScrollEdges()
        Text("New pieces join when they're ready. There's no schedule to keep up with.")
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }

    private func tile(_ piece: PlusCollectionPiece) -> some View {
      let has = piece.colours.contains { owned.contains($0.id) }
      return VStack(alignment: .leading, spacing: Space.xs) {
        CachedThumbnail(
          name: "Item_\(piece.first.id)", maxPixels: PlusArt.tilePixels, inset: Space.s
        )
        .frame(width: artSide, height: artSide)
        .wellSurface()
        Text(piece.name)
          .font(.ourioCaption.weight(.semibold))
          .foregroundStyle(Ink.text)
          .lineLimit(1)
        Text(has ? "Yours" : piece.colours.count > 1 ? "\(piece.colours.count) colours" : " ")
          .font(.ourioCaption)
          .foregroundStyle(has ? Ink.accentText : Ink.textSecondary)
      }
      .frame(width: artSide)
      .accessibilityElement(children: .combine)
    }
  }

  /// The plans to pick from and their terms. The button that buys the picked one is pinned at the
  /// sheet's bottom edge (`SubscribeButton`), with `status` above it.
  private struct OfferView: View {
    let model: PlusModel
    let shelf: PlusMachine.Shelf

    private var busy: Bool { model.state.isBusy }

    var body: some View {
      VStack(alignment: .leading, spacing: Space.section) {
        if shelf.offers.isEmpty {
          NotOnSale(labs: model.labs)
        } else {
          VStack(alignment: .leading, spacing: Space.m) {
            ForEach(shelf.offers) { offer in
              PlanCard(offer: offer, selected: offer.plan == shelf.plan) {
                model.send(PlusMachine.Event.planPicked(offer.plan))
              }
              .disabled(busy)
            }
          }

          if let offer = shelf.selected {
            Text(PlusTerms.terms(offer, today: .now))
              .font(.ourioCallout)
              .foregroundStyle(Ink.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("plusTerms")
          }
        }

        HStack(spacing: Space.m) {
          Button("Restore purchase") { model.send(PlusMachine.Event.restoreTapped) }
            .disabled(busy)
            .accessibilityIdentifier("restorePlus")
          Link("Terms", destination: PlusLinks.terms)
          Link("Privacy", destination: PlusLinks.privacy)
        }
        .font(.ourioCaption)
        .foregroundStyle(Ink.accentText)
        .frame(maxWidth: .infinity)
      }
    }

    static func status(_ state: PlusMachine.State, shelf: PlusMachine.Shelf) -> String? {
      switch state {
      case .waiting: "Waiting for a parent to say yes. Nothing to do here."
      case .delivering: "Paid. Plus starts as soon as Ourio reaches its server."
      case .offered: shelf.failure.map(message)
      case .idle, .loading, .notOffered, .unavailable, .buying, .restoring, .mine, .partners: nil
      }
    }

    static func message(_ error: PaymentsError) -> String {
      switch error {
      case .subscriptionTaken:
        "This subscription belongs to another Ourio account on this Apple Account."
      case .notAllowed: "Purchases are turned off on this iPhone."
      case .unavailable: "Couldn't reach the store. Nothing was charged; try again."
      case .rejected, .failed, .unknownProduct: "That didn't go through. Nothing was charged."
      }
    }
  }

  /// One plan to pick: its price as the store gives it, and its free week when the store offers one.
  private struct PlanCard: View {
    let offer: PlusOffer
    let selected: Bool
    let pick: () -> Void

    var body: some View {
      Button(action: pick) {
        Card(state: selected ? .selected : .rest) {
          HStack(alignment: .center, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
              HStack(spacing: Space.s) {
                Text(PlusTerms.planName(offer.plan))
                  .font(.ourioHeadline)
                  .foregroundStyle(Ink.text)
                if offer.trialDays > 0 {
                  Chip(PlusTerms.trialChip(offer.trialDays), style: .honey)
                }
              }
              Text(PlusTerms.price(offer))
                .font(.ourioTitle.monospacedDigit())
                .foregroundStyle(Ink.text)
              Text(PlusTerms.planLine(offer))
                .font(.ourioCaption)
                .foregroundStyle(Ink.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
              .ourioScaledFont(size: 24, relativeTo: .title2)
              .foregroundStyle(selected ? Ink.accentText : Ink.textTertiary)
          }
        }
      }
      .buttonStyle(PressScaleStyle())
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
      .accessibilityIdentifier("plan-\(offer.plan.rawValue)")
    }
  }

  /// No product came from the store: the agreement isn't signed, or the store couldn't be reached.
  private struct NotOnSale: View {
    let labs: Bool

    var body: some View {
      Card {
        VStack(alignment: .leading, spacing: Space.s) {
          CardHeader(
            "Not on sale yet",
            detail:
              "Ourio Plus opens here soon. Nothing can be bought today, and nothing is charged.",
            symbol: "clock.fill", tint: .honey, opens: false)
          if labs {
            Text("Labs: Settings → Labs → Ourio Plus lets this pair try it on the dev server.")
              .font(.ourioCaption)
              .foregroundStyle(Ink.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      .accessibilityIdentifier("plusNotOnSale")
    }
  }

  private struct HasPlus: View {
    let plus: PlusResponse
    let mine: Bool

    var body: some View {
      GroupedSection(header: "Your Plus", footer: footer, inset: 0) {
        Row("Parcels so far") { value("\(plus.opened + plus.parcels.count)") }
        Row("Waiting to be opened") { value("\(plus.parcels.count)") }
        if let next = plus.nextParcel.flatMap(PlusTerms.day) {
          Row(plus.state.isTrial ? "First parcel" : "Next parcel") { value(next) }
        }
        if let plan {
          Row(plan)
        }
      }
    }

    static func headline(_ plus: PlusResponse, mine: Bool, petName: String) -> String {
      switch plus.state {
      case .grace: "Apple couldn't take the payment. Check it in Settings; parcels keep coming."
      case .ending(_, let until):
        "Plus runs until \(PlusTerms.day(until) ?? until). Everything you chose stays."
      case .trial(_, let endsOn):
        "Your free week runs until \(PlusTerms.day(endsOn) ?? endsOn). \(petName) says thanks."
      case .active, .none, .ended:
        mine
          ? "Plus is on for the two of you. \(petName) says thanks."
          : "Your partner set up Plus for the two of you."
      case .shared: "Your partner set up Plus for the two of you."
      }
    }

    private var plan: String? {
      switch plus.state {
      case .active(let plan, _), .ending(let plan, _), .grace(let plan):
        PlusTerms.planName(plan)
      case .trial(let plan, _): "\(PlusTerms.planName(plan)), free week"
      case .none, .shared, .ended: nil
      }
    }

    private var footer: String? {
      if plus.bothPay {
        return "You both pay for Plus, and a pair gets one parcel a month either way. "
          + "Either of you can cancel without losing anything."
      }
      if case .trial = plus.state, mine {
        return "Your first parcel comes with the first payment. Cancel before then and nothing is "
          + "charged; what you placed stays."
      }
      return mine
        ? "Cancelling keeps everything you both chose or placed."
        : "Your partner looks after the subscription."
    }

    private func value(_ text: String) -> some View {
      Text(text).font(.ourioCallout.monospacedDigit()).foregroundStyle(Ink.textSecondary)
    }
  }

  /// Apple's own pages: the app has no cancel or refund flow of its own.
  private struct ManageLinks: View {
    let trial: Bool

    var body: some View {
      GroupedSection(inset: 0) {
        Link(destination: PlusLinks.manage) {
          Row(trial ? "Manage or cancel the free week" : "Manage subscription") { RowChevron() }
        }
        Link(destination: PlusLinks.refund) {
          Row("Request a refund") { RowChevron() }
        }
      }
    }
  }

  /// One parcel's choice: any piece the pair hasn't got, up to the ceiling's price.
  public struct ParcelChooser: View {
    let model: PlusModel
    let shop: ShopModel
    let petName: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The colour each collection piece shows, by piece id; its first colour until one is tapped.
    @State private var colours: [String: String] = [:]

    private var items: [ShopItem] {
      ParcelChoices.items(owned: shop.owned, cat: petName)
    }

    private var collection: [PlusCollectionPiece] {
      PlusCollection.pieces(cat: petName).filter { piece in
        piece.colours.contains { !shop.owned.contains($0.id) }
      }
    }

    public init(model: PlusModel, shop: ShopModel, petName: String) {
      self.model = model
      self.shop = shop
      self.petName = petName
    }

    public var body: some View {
      BilletSheet(
        "Choose one thing", subtitle: "It's a gift: no coins needed.", size: .large
      ) {
        content
      } primary: {
        primary
      } secondary: {
        if !isOpened {
          SecondaryButton("Not now", style: .quiet) {
            model.send(ParcelMachine.Event.closeTapped)
            dismiss()
          }
          .disabled(model.parcel.isOpening)
        }
      }
      .interactiveDismissDisabled(model.parcel.isOpening)
    }

    @ViewBuilder private var content: some View {
      switch model.parcel {
      case .opened(let offer):
        EmptyState(
          symbol: "gift.fill", title: "It's yours",
          text: "\(name(of: offer)) is in your room's closet, for the two of you.")
      case .closed, .choosing, .picked, .opening, .failed:
        VStack(alignment: .leading, spacing: Space.section) {
          if !collection.isEmpty {
            SectionHeader("The Plus collection")
            ItemGrid {
              ForEach(collection) { piece in
                collectionCard(piece)
              }
            }
            SectionHeader("From the Shop")
          }
          ItemGrid {
            ForEach(items) { item in
              shopCard(item)
            }
          }
          if let failure { Text(failure).font(.ourioCallout).foregroundStyle(Ink.textSecondary) }
        }
      }
    }

    /// Pinned under the list: disabled until one thing is chosen, then it names that thing.
    @ViewBuilder private var primary: some View {
      if isOpened {
        PrimaryButton("Done") {
          model.send(ParcelMachine.Event.closeTapped)
          dismiss()
        }
      } else {
        Button {
          model.send(ParcelMachine.Event.confirmTapped)
        } label: {
          if model.parcel.isOpening {
            ProgressView().tint(Ink.heroInk)
          } else if let picked {
            Text("Choose \(name(of: picked))").lineLimit(1)
          } else {
            Text("Choose one")
          }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(picked == nil || model.parcel.isOpening)
        .accessibilityIdentifier("confirmParcel")
      }
    }

    private var isOpened: Bool {
      if case .opened = model.parcel { true } else { false }
    }

    private func shopCard(_ item: ShopItem) -> some View {
      let offer = ParcelOffer.item(RoomItemId(item.id))
      let choose = { model.send(ParcelMachine.Event.offerPicked(offer)) }
      return ItemCard(
        item.name, subtitle: nil, opens: "Chooses \(item.name)", open: choose,
        selected: picked == offer
      ) {
        art(item)
      } footer: {
        EmptyView()
      }
    }

    private var picked: ParcelOffer? {
      switch model.parcel {
      case .picked(_, let offer), .opening(_, let offer), .failed(_, let offer, _): offer
      case .closed, .choosing, .opened: nil
      }
    }

    private var failure: String? {
      guard case .failed(_, _, let error) = model.parcel else { return nil }
      return switch error {
      case .owned: "You have that one already. Choose something else."
      case .refused: "That one can't come in a parcel. Choose something else."
      case .gone: "This parcel was opened already."
      case .unavailable: "Couldn't reach Ourio. The parcel waits; try again."
      }
    }

    /// A piece of the collection: its colours as little pictures to pick from, the colour shown
    /// being the one chosen.
    private func collectionCard(_ piece: PlusCollectionPiece) -> some View {
      let open = piece.colours.filter { !shop.owned.contains($0.id) }
      let shown = open.first { $0.id == colours[piece.id] } ?? open[0]
      let offer = ParcelOffer.item(RoomItemId(shown.id))
      let choose = { model.send(ParcelMachine.Event.offerPicked(offer)) }
      let title =
        piece.colours.count > 1 ? "\(piece.name), \(shown.name.lowercased())" : piece.name
      return ItemCard(
        title, subtitle: piece.blurb, opens: "Chooses \(piece.name)", open: choose,
        selected: picked == offer
      ) {
        thumbnail("Item_\(shown.id)")
      } leadingBadge: {
        Chip("Plus", symbol: "sparkles", style: .honey)
      } trailingBadge: {
        EmptyView()
      } footer: {
        if open.count > 1 {
          ColourPicker(colours: open, selected: shown.id) { id in
            colours[piece.id] = id
            model.send(ParcelMachine.Event.offerPicked(.item(RoomItemId(id))))
          }
        }
      }
    }

    private func name(of offer: ParcelOffer) -> String {
      switch offer {
      case .item(let id):
        Catalog.name(id.rawValue, cat: petName) ?? "It"
      case .ink(let id): shop.inks.first { $0.id == id.rawValue }?.name ?? "The ink"
      case .postage: "The stamp"
      }
    }

    private func art(_ item: ShopItem) -> some View {
      thumbnail(item.thumbnail)
    }

    private func thumbnail(_ name: String) -> some View {
      let pixels =
        typeSize.isAccessibilitySize ? Thumbnails.wideTilePixels : Thumbnails.gridTilePixels
      return CachedThumbnail(name: name, maxPixels: pixels, inset: Space.s) {
        Image(systemName: "cube.box")
          .ourioScaledFont(size: 34, relativeTo: .largeTitle)
          .foregroundStyle(Ink.textTertiary)
      }
    }
  }

  /// A collection piece's colours as small round pictures of it, the chosen one ringed in honey.
  /// They wrap onto a second line rather than push the card wider than its grid column.
  private struct ColourPicker: View {
    let colours: [PlusCollectionPiece.Colour]
    let selected: String
    let pick: (String) -> Void
    /// A swatch is 36 pt, up to about 54 at the largest text sizes: 162 px at 3x.
    static let swatchPixels = 192

    var body: some View {
      FlowRow(spacing: Space.xs) {
        ForEach(colours) { colour in
          SwatchButton(colour.name, isOn: colour.id == selected) {
            pick(colour.id)
          } picture: {
            CachedThumbnail(name: "Item_\(colour.id)", maxPixels: Self.swatchPixels)
          }
        }
      }
    }
  }

  /// Buys the plan picked on the sheet; its label carries the price the store gives.
  private struct SubscribeButton: View {
    let model: PlusModel
    let offer: PlusOffer

    var body: some View {
      Button {
        model.send(PlusMachine.Event.buyTapped)
      } label: {
        if case .buying = model.state {
          ProgressView().tint(Ink.heroInk)
        } else {
          Text(PlusTerms.button(offer))
        }
      }
      .buttonStyle(PrimaryButtonStyle())
      .disabled(model.state.isBusy)
      .accessibilityIdentifier("subscribe")
    }
  }

  extension PlusMachine.State {
    var isLoading: Bool {
      switch self {
      case .idle, .loading: true
      case .notOffered, .unavailable, .offered, .buying, .waiting, .delivering, .restoring, .mine,
        .partners:
        false
      }
    }

    var isBusy: Bool {
      switch self {
      case .buying, .restoring: true
      case .idle, .loading, .notOffered, .unavailable, .offered, .waiting, .delivering, .mine,
        .partners:
        false
      }
    }
  }

  extension ParcelMachine.State {
    var isOpening: Bool {
      if case .opening = self { true } else { false }
    }
  }
#endif
