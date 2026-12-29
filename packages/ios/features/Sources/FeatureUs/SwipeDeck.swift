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
    /// The top card's height: the sheet's free height, never less than `DateIdeaCard.height`.
    var cardHeight: CGFloat = DateIdeaCard.height
    var onSwipe: (DateIdea, Bool) -> Void

    @State private var drag: CGSize = .zero
    @State private var flying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let flingDistance: CGFloat = 110

    /// 0 at rest, 1 once the top card is dragged far enough to fling; the cards behind rise with it.
    private var progress: CGFloat { min(1, abs(drag.width) / Self.flingDistance) }

    var body: some View {
      VStack(spacing: Space.xl) {
        deckStack
        HStack(spacing: Space.xl) {
          passButton
          likeButton
        }
        .frame(maxWidth: .infinity)
      }
    }

    private var deckStack: some View {
      ZStack(alignment: .top) {
        ForEach(Array(deck.prefix(3).enumerated()).reversed(), id: \.element.id) { index, idea in
          stackedCard(idea, index: index)
        }
      }
      .frame(maxWidth: .infinity)
      .frame(height: cardHeight + 22)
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
        .offset(y: reduceMotion ? 0 : depth * 12)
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
      RoundButton(symbol: "xmark", label: "Pass", scale: .large) { fling(liked: false) }
    }

    private var likeButton: some View {
      RoundButton(symbol: "heart.fill", label: "Love", style: .honey, scale: .large) {
        fling(liked: true)
      }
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

  struct DateIdeaCard: View {
    static let height: CGFloat = 420

    let idea: DateIdea
    var height: CGFloat = Self.height

    /// The picture takes what the words leave of the card's height, so a longer title never moves
    /// the card's edges; the words sit on the card in its own ink, legible over any picture.
    var body: some View {
      VStack(alignment: .leading, spacing: Space.m) {
        DateScenePicture(art: idea.art, scrim: false)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .corners(.inner)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Space.xs) {
          Text(idea.title)
            .font(.ourioTitle)
            .foregroundStyle(Ink.text)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
          Text(idea.pitch)
            .font(.ourioCallout)
            .foregroundStyle(Ink.textSecondary)
            .lineLimit(2, reservesSpace: true)
            .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Space.s) {
          tag(idea.place.title, symbol: idea.place.icon.symbol)
          tag(idea.cost.title, symbol: idea.cost.symbol)
          tag(idea.time.title, symbol: idea.time.symbol)
        }
      }
      .padding(CardMetrics.padding)
      .frame(maxWidth: .infinity)
      .frame(height: height)
      .cardSurface()
      .accessibilityElement(children: .combine)
    }

    private func tag(_ text: String, symbol: String) -> some View {
      Chip(text, symbol: symbol)
    }
  }

  struct DateScenePicture: View {
    /// An idea's picture, fetched from the server; nil for the Plans backdrop, which ships with the app.
    var art: DateIdea.Art?
    /// For words laid over the picture: its foot darkened, and its own colour while it loads. Off where
    /// the words sit beside it, which then stands in a quiet well until the picture arrives.
    var scrim = true

    /// The pictures are immutable, so `URLCache` keeps them across launches. A build without a server shows only
    /// each picture's colour, or the well.
    @Environment(\.usServer) private var server

    var body: some View {
      ground
        .overlay {
          if let art {
            AsyncImage(
              url: server?.baseURL.appending(path: art.path),
              transaction: Transaction(animation: .easeOut(duration: 0.2))
            ) { phase in
              phase.image?.resizable().scaledToFill()
            }
          } else {
            Image(decorative: "DateScene-plans")
              .resizable()
              .scaledToFill()
          }
        }
        .overlay {
          if scrim {
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0.35),
                .init(color: Ink.screen.opacity(0.88), location: 1),
              ],
              startPoint: .top, endPoint: .bottom)
          }
        }
        .clipped()
    }

    @ViewBuilder private var ground: some View {
      if scrim {
        Color(hex: art.flatMap { UInt32($0.color.dropFirst(), radix: 16) } ?? 0x6B4A35)
      } else {
        Color.clear.wellSurface()
      }
    }
  }
#endif
