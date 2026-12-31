#if canImport(UIKit)
  import MomentsInterface
  import WidgetInterface
  import WidgetUI
  import PhotosUI
  import SwiftUI
  import Design
  import UsInterface

  /// Owns the drag so gesture frames redraw only the cards, not the screen that builds the deck.
  struct SwipeDeck: View {
    let deck: [DateIdea]
    /// The top card's height when it has a picture: the sheet's free height.
    var cardHeight: CGFloat?
    var onSwipe: (DateIdea, Bool) -> Void

    @State private var drag: CGSize = .zero
    @State private var flying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let flingDistance: CGFloat = 110
    /// How far each card behind the top one shows under it.
    private static let step: CGFloat = 12
    private static let shownBehind = 2

    /// 0 at rest, 1 once the top card is dragged far enough to fling; the cards behind rise with it.
    private var progress: CGFloat { min(1, abs(drag.width) / Self.flingDistance) }

    var body: some View {
      VStack(spacing: Space.xl) {
        deckStack
        HStack(spacing: 28) {
          passButton
          likeButton
        }
        .frame(maxWidth: .infinity)
      }
    }

    /// The top card and the ones peeking under it, with their place from the top.
    private var shown: [(offset: Int, element: DateIdea)] {
      Array(deck.prefix(Self.shownBehind + 1).enumerated())
    }

    private var deckStack: some View {
      ZStack(alignment: .top) {
        ForEach(shown.reversed(), id: \.element.id) { index, idea in
          stackedCard(idea, index: index)
        }
      }
      .frame(maxWidth: .infinity)
      .padding(.bottom, Self.step * CGFloat(Self.shownBehind))
    }

    /// One view path for every position, so a card keeps its identity (and its drawn picture) while it moves from
    /// the back of the stack to the top; an if/else here would rebuild it with a crossfade.
    private func stackedCard(_ idea: DateIdea, index: Int) -> some View {
      let top = index == 0
      // Each card behind moves one step forward as the top one is dragged away.
      let depth = top ? 0 : CGFloat(index) - progress
      return DateIdeaCard(idea: idea, height: cardHeight)
        .overlay(alignment: .topLeading) {
          stamp(
            "LOVE", tint: Color.blushPink, strength: top ? drag.width / Self.flingDistance : 0
          )
          .padding(Space.section)
        }
        .overlay(alignment: .topTrailing) {
          stamp(
            "NOPE", tint: Ink.textSecondary, strength: top ? -drag.width / Self.flingDistance : 0
          )
          .padding(Space.section)
        }
        .scaleEffect(reduceMotion ? 1 : 1 - depth * 0.05, anchor: .bottom)
        .offset(y: reduceMotion ? 0 : depth * Self.step)
        .rotationEffect(.degrees(top && !reduceMotion ? drag.width / 20 : 0))
        .offset(top ? drag : .zero)
        .zIndex(Double(3 - index))
        // A flung card is already off screen when it leaves; with Reduce Motion it fades where it is.
        .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .identity))
        .gesture(cardDrag, including: top ? .all : .subviews)
    }

    private func stamp(_ text: String, tint: Color, strength: CGFloat) -> some View {
      Text(text)
        .font(.ourioTitle)
        .foregroundStyle(tint)
        .padding(.horizontal, Space.m)
        .padding(.vertical, 3)
        .rotationEffect(.degrees(text == "LOVE" ? -14 : 14))
        .opacity(Double(min(1, max(0, strength))))
    }

    private var passButton: some View {
      RoundButton(symbol: "xmark", label: "Pass") { fling(liked: false) }
    }

    private var likeButton: some View {
      RoundButton(symbol: "heart.fill", label: "Love", style: .honey) { fling(liked: true) }
    }

    private var cardDrag: some Gesture {
      DragGesture(minimumDistance: 8)
        .onChanged { value in
          guard !flying else { return }
          drag = value.translation
        }
        .onEnded { value in
          guard !flying else { return }
          // A quick flick counts as well as a long drag.
          let throwWidth = value.predictedEndTranslation.width
          if abs(value.translation.width) > Self.flingDistance
            || abs(throwWidth) > Self.flingDistance * 2.5
          {
            fling(liked: throwWidth > 0)
          } else {
            withAnimation(Motion.spring(0.35)) { drag = .zero }
          }
        }
    }

    private func fling(liked: Bool) {
      guard !flying, !deck.isEmpty else { return }
      flying = true
      if reduceMotion {
        commitSwipe(liked: liked)
        return
      }
      // The cards behind finish rising during the throw, so the hand-off below lands on the same frame.
      withAnimation(.easeIn(duration: 0.2)) {
        drag = CGSize(width: liked ? 640 : -640, height: drag.height + 40)
      } completion: {
        commitSwipe(liked: liked)
      }
    }

    private func commitSwipe(liked: Bool) {
      guard let idea = deck.first else {
        flying = false
        return
      }
      withAnimation(
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.82)
      ) {
        onSwipe(idea, liked)
        drag = .zero
        flying = false
      }
    }
  }

  /// One idea, words first on the card surface. Its picture lives on the server, so a build without
  /// one lays the card out from its words alone rather than holding an empty frame for art.
  struct DateIdeaCard: View {
    let idea: DateIdea
    /// The deck's height for a card with a picture, which takes what the words leave; nil sizes the
    /// card to its content.
    var height: CGFloat?

    @Environment(\.usServer) private var server

    /// The pictures are portrait; a card sized to its content shows them a little wider than tall.
    private static let pictureAspect: CGFloat = 4 / 3
    private static let titleLines = 2
    private static let pitchLines = 3

    var body: some View {
      VStack(alignment: .leading, spacing: CardMetrics.padding) {
        if let url = DateIdeaPicture.url(for: idea, server: server) {
          picture(url)
        }
        words
      }
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .padding(CardMetrics.padding)
      .frame(height: server == nil ? nil : height, alignment: .top)
      .cardSurface()
      .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func picture(_ url: URL) -> some View {
      let art = DateIdeaPicture(url: url, color: idea.art.color)
      if height == nil {
        art
          .aspectRatio(Self.pictureAspect, contentMode: .fit)
          .corners(.inner)
      } else {
        art
          .frame(maxHeight: .infinity)
          .corners(.inner)
      }
    }

    /// Every line keeps its room, so the cards of a deck share one height whatever their words.
    private var words: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        Text(idea.title)
          .font(.ourioTitle)
          .foregroundStyle(Ink.text)
          .lineLimit(Self.titleLines, reservesSpace: true)
        Text(idea.pitch)
          .font(.ourioCallout)
          .foregroundStyle(Ink.textSecondary)
          .lineLimit(Self.pitchLines, reservesSpace: true)
        FlowRow(spacing: Space.s) {
          Chip(idea.place.title, symbol: idea.place.icon.symbol)
          Chip(idea.cost.title, symbol: idea.cost.symbol)
          Chip(idea.time.title, symbol: idea.time.symbol)
        }
        .padding(.top, Space.xs)
      }
    }
  }

  /// An idea's picture from the server. The pictures never change, so `URLCache` keeps them across
  /// launches; until one arrives the frame shows its average colour.
  struct DateIdeaPicture: View {
    let url: URL
    /// `#RRGGBB`, from the catalog.
    let color: String

    private static let fallback: UInt32 = 0x6B4A35

    static func url(for idea: DateIdea, server: (any UsServer)?) -> URL? {
      server?.baseURL.appending(path: idea.art.path)
    }

    var body: some View {
      Color(hex: UInt32(color.dropFirst(), radix: 16) ?? Self.fallback)
        .overlay {
          AsyncImage(url: url, transaction: Transaction(animation: Motion.fade())) { phase in
            phase.image?.resizable().scaledToFill()
          }
        }
        .clipped()
        .accessibilityHidden(true)
    }
  }

  /// A match waiting to be planned, on the shelf in Our dates: its picture when the server has one,
  /// then its title.
  struct MatchTile: View {
    let idea: DateIdea

    @Environment(\.usServer) private var server

    private static let width: CGFloat = 156
    private static let titleLines = 2

    var body: some View {
      VStack(alignment: .leading, spacing: Space.s) {
        if let url = DateIdeaPicture.url(for: idea, server: server) {
          DateIdeaPicture(url: url, color: idea.art.color)
            .aspectRatio(1, contentMode: .fit)
            .corners(.inner)
        }
        Text(idea.title)
          .font(.ourioHeadline)
          .foregroundStyle(Ink.text)
          .multilineTextAlignment(.leading)
          .lineLimit(Self.titleLines, reservesSpace: true)
      }
      .frame(width: Self.width, alignment: .topLeading)
      .padding(CardMetrics.padding)
      .cardSurface()
    }
  }
#endif
