#if canImport(UIKit)
  import Design
  import SwiftUI
  import TiersInterface

  /// The board cards are ranked on (docs/tier-lists.md#rank): five lanes, S on top, and the tray
  /// of cards still to place docked under them. A card follows the finger from its first move;
  /// the lane under it lights and opens a gap where it will land. A tap on a card and then on a
  /// lane, and the card's VoiceOver actions, end in the same moves.
  struct TiersBoard: View {
    let model: TiersModel
    let board: TierBoard

    @State private var drag: BoardDrag?
    /// Set while a finger is down on a card; the system clears it when it takes the touch away
    /// (a sheet or a scroll), which `onEnded` never reports.
    @GestureState private var touching: String?
    @State private var lanes: [TierRow?: CGRect] = [:]
    @State private var tiles: [String: CGRect] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "tiersBoard"
    /// A tray card lifts once the finger goes more up or down than along, so a sideways swipe
    /// scrolls the tray instead.
    private static let trayLiftDistance: CGFloat = 6

    var body: some View {
      VStack(spacing: Space.s) {
        ForEach(TierRow.allCases, id: \.self) { row in
          lane(row)
        }
        tray
      }
      .coordinateSpace(.named(Self.space))
      .overlay(alignment: .topLeading) { liftedTile }
      .interactiveDismissDisabled(board.placedCount > 0 || drag != nil)
      .sensoryFeedback(.selection, trigger: drag?.card)
      .sensoryFeedback(.selection, trigger: drag?.target)
      .onChange(of: touching) { _, now in
        guard now == nil else { return }
        // The gesture state may clear before `onEnded` runs; a drop that did end has cleared
        // `drag` by the next turn of the main actor.
        Task { @MainActor in cancelLostDrag() }
      }
    }

    // MARK: Lanes

    private func lane(_ row: TierRow) -> some View {
      let cards = shownCards(in: row)
      return HStack(alignment: .top, spacing: Space.s) {
        LaneLabel(row.letter, tint: TierTint.color(row))
        LazyVGrid(columns: columns, spacing: RankMetrics.tileSpacing) {
          ForEach(cards) { slot in
            tileSlot(slot, row: row)
          }
          if cards.isEmpty {
            Color.clear.aspectRatio(RankMetrics.tileAspect, contentMode: .fit)
          }
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(Space.xs)
      .laneSurface(tint: TierTint.color(row), highlighted: isTarget(row))
      .onGeometryChange(for: CGRect.self) {
        $0.frame(in: .named(Self.space))
      } action: {
        lanes[row] = $0
      }
      .contentShape(.rect)
      .onTapGesture { model.send(.board(.tapRow(row))) }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(TiersCopy.rowLabel(row, cards: board.cards(in: row)))
      .accessibilityIdentifier("tiersLane-\(row.rawValue)")
    }

    private var columns: [GridItem] {
      Array(
        repeating: GridItem(.flexible(), spacing: RankMetrics.tileSpacing),
        count: RankMetrics.columns)
    }

    // MARK: Tray

    private var tray: some View {
      VStack(alignment: .leading, spacing: Space.xs) {
        Text(TiersCopy.stillToPlace)
          .font(.ourioCaption)
          .foregroundStyle(Ink.textSecondary)
        ScrollView(.horizontal) {
          HStack(spacing: RankMetrics.tileSpacing) {
            ForEach(shownCards(in: nil)) { slot in
              tileSlot(slot, row: nil)
                .containerRelativeFrame(
                  .horizontal, count: RankMetrics.columns + 1, spacing: RankMetrics.tileSpacing)
            }
            if board.unplaced.isEmpty && drag == nil {
              Text(TiersCopy.allPlaced)
                .font(.ourioCaption)
                .foregroundStyle(Ink.textTertiary)
                .frame(maxHeight: .infinity)
            }
          }
          .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(drag != nil)
        .scrollClipDisabled()
        .frame(minHeight: Size.button)
      }
      .padding(Space.s)
      .laneSurface(tint: nil, highlighted: isTarget(nil))
      .onGeometryChange(for: CGRect.self) {
        $0.frame(in: .named(Self.space))
      } action: {
        lanes[nil] = $0
      }
      .contentShape(.rect)
      .onTapGesture { model.send(.board(.tapUnplaced)) }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("tiersTray")
    }

    // MARK: Tiles

    @ViewBuilder private func tileSlot(_ slot: BoardSlot, row: TierRow?) -> some View {
      switch slot.kind {
      case .card:
        tile(slot.card, row: row, mode: board.picked == slot.card.id ? .picked : .resting)
      case .origin:
        tile(slot.card, row: row, mode: .placeholder)
      case .gap:
        TiersTile(model: model, card: slot.card, row: row, mode: .placeholder)
          .accessibilityHidden(true)
      }
    }

    private func tile(_ card: TierCard, row: TierRow?, mode: RankTileMode) -> some View {
      TiersTile(model: model, card: card, row: row, mode: mode)
        .onGeometryChange(for: CGRect.self) {
          $0.frame(in: .named(Self.space))
        } action: {
          tiles[card.id] = $0
        }
        .onTapGesture { model.send(.board(.pick(card.id))) }
        .modifier(DragAttachment(inTray: row == nil, gesture: dragGesture(card, from: row)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TiersCopy.cardLabel(card, row: row))
        .accessibilityAddTraits(board.picked == card.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.send(.board(.pick(card.id))) }
        .accessibilityActions {
          ForEach(TierRow.allCases, id: \.self) { target in
            Button(TiersCopy.moveTo(target)) { model.send(.board(.place(card.id, target))) }
          }
          Button(TiersCopy.notPlaced) { model.send(.board(.place(card.id, nil))) }
        }
        .accessibilityIdentifier("tiersCard-\(card.id)")
    }

    @ViewBuilder private var liftedTile: some View {
      if let drag, let card = board.cards.first(where: { $0.id == drag.card }) {
        TiersTile(
          model: model, card: card, row: drag.target.flatMap { $0 }, mode: .lifted
        )
        .frame(width: drag.size.width, height: drag.size.height)
        .position(drag.location)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      }
    }

    // MARK: Dragging

    private func dragGesture(_ card: TierCard, from row: TierRow?) -> some Gesture {
      DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
        .updating($touching) { _, touching, _ in
          touching = card.id
        }
        .onChanged { value in
          moved(card, from: row, value: value)
        }
        .onEnded { value in
          dropped(card, at: value.location)
        }
    }

    private func moved(_ card: TierCard, from row: TierRow?, value: DragGesture.Value) {
      if drag == nil {
        guard row != nil || Self.liftsFromTray(value.translation) else { return }
        guard let frame = tiles[card.id] else { return }
        drag = BoardDrag(card: card.id, size: frame.size, location: value.location, target: row)
      }
      drag?.location = value.location
      drag?.target = lane(at: value.location)
      drag?.index = drag?.target.flatMap { target in
        insertionIndex(in: target, at: value.location, moving: card.id)
      }
    }

    private func dropped(_ card: TierCard, at location: CGPoint) {
      guard let current = drag else { return }
      withAnimation(settle) {
        if let target = current.target {
          let index = current.index ?? (target.map { board.cards(in: $0) } ?? board.unplaced).count
          model.send(.board(.drop(card.id, target, index: index)))
        }
        drag = nil
      }
    }

    /// The touch went to the system mid-drag: the card goes back where it came from.
    private func cancelLostDrag() {
      guard drag != nil else { return }
      withAnimation(settle) {
        drag = nil
      }
    }

    private var settle: Animation {
      reduceMotion ? Motion.fade() : Motion.spring()
    }

    private static func liftsFromTray(_ translation: CGSize) -> Bool {
      abs(translation.height) > trayLiftDistance && abs(translation.height) > abs(translation.width)
    }

    /// The lane under a point: `.some(row)`, `.some(nil)` for the tray, nil for neither.
    private func lane(at point: CGPoint) -> TierRow?? {
      lanes.first { $0.value.contains(point) }.map { $0.key }
    }

    /// Where a card dropped at `point` goes among the lane's other cards, in reading order.
    private func insertionIndex(in row: TierRow?, at point: CGPoint, moving card: String) -> Int {
      let others = (row.map { board.cards(in: $0) } ?? board.unplaced).filter { $0.id != card }
      return others.filter { other in
        guard let frame = tiles[other.id] else { return false }
        if frame.maxY < point.y { return true }
        return frame.minY <= point.y && frame.midX < point.x
      }
      .count
    }

    private func isTarget(_ row: TierRow?) -> Bool {
      guard let drag, let target = drag.target else { return false }
      return target == row
    }

    /// A lane's cards as drawn now. The lifted card's own tile stays in its lane as a faint
    /// outline, because its view holds the drag: were it removed, the system would cancel the
    /// gesture with no end. Over its own lane the outline moves to where the card will land; over
    /// another lane a gap opens there.
    private func shownCards(in row: TierRow?) -> [BoardSlot] {
      let cards = row.map { board.cards(in: $0) } ?? board.unplaced
      guard let drag, let lifted = cards.first(where: { $0.id == drag.card }) ?? liftedElsewhere
      else {
        return cards.map { BoardSlot(card: $0, kind: .card) }
      }
      let isHome = cards.contains { $0.id == drag.card }
      let isTarget = drag.target.map { $0 == row } ?? false
      var slots = cards.map { BoardSlot(card: $0, kind: $0.id == drag.card ? .origin : .card) }
      if isHome && isTarget, let from = slots.firstIndex(where: { $0.kind == .origin }) {
        let origin = slots.remove(at: from)
        slots.insert(origin, at: min(drag.index ?? slots.count, slots.count))
      } else if isTarget {
        let gap = BoardSlot(card: lifted, kind: .gap)
        slots.insert(gap, at: min(drag.index ?? slots.count, slots.count))
      }
      return slots
    }

    private var liftedElsewhere: TierCard? {
      drag.flatMap { drag in board.cards.first { $0.id == drag.card } }
    }
  }

  /// The card under the finger.
  private struct BoardDrag: Equatable {
    let card: String
    let size: CGSize
    var location: CGPoint
    /// The lane under it: `.some(nil)` is the tray; nil is outside every lane.
    var target: TierRow??
    var index: Int?
  }

  /// A card in a lane, the lifted card's own outline, or the gap that waits for it in another lane.
  private struct BoardSlot: Identifiable {
    enum Kind { case card, origin, gap }

    let card: TierCard
    let kind: Kind

    var id: String {
      switch kind {
      case .card, .origin: card.id
      case .gap: "gap"
      }
    }
  }

  /// In the tray the drag runs beside the tray's scrolling; in a lane it alone has the touch.
  private struct DragAttachment<G: Gesture>: ViewModifier {
    let inTray: Bool
    let gesture: G

    func body(content: Content) -> some View {
      if inTray {
        content.simultaneousGesture(gesture)
      } else {
        content.gesture(gesture)
      }
    }
  }

  /// One card on the board: its photo or emoji over its word, in its lane's colour.
  struct TiersTile: View {
    let model: TiersModel
    let card: TierCard
    let row: TierRow?
    let mode: RankTileMode

    var body: some View {
      RankTile(card.word, tint: row.map(TierTint.color), mode: mode) {
        picture
      }
    }

    private var picture: AnyView {
      if let key = card.picture?.photoKey {
        return AnyView(TiersPhoto(model: model, key: key))
      }
      return AnyView(RankEmoji(card.emoji ?? String(card.word.prefix(1))))
    }
  }

  /// A card's photo, read once and kept by the model.
  struct TiersPhoto: View {
    let model: TiersModel
    let key: String

    var body: some View {
      Group {
        if let data = model.photos[key], let image = UIImage(data: data) {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else {
          Color.clear
        }
      }
      .corners(.inner)
      .accessibilityHidden(true)
      .task(id: key) { await model.readPhoto(key) }
    }
  }
#endif
