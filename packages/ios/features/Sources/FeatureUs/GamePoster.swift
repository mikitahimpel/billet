#if canImport(UIKit)
  import Design
  import SwiftUI
  import UIKit

  /// A game's poster art on the Us shelf: the couple's own cat on a warm scene with the game's prop.
  public struct GamePoster: View {
    public enum Game {
      case whoKnows
      case drawGuess
      case sudoku
      case shelf
      case keys
      case checkers
      /// The kitchen (docs/kitchen-cooking.md): a stack of pancakes beside her.
      case kitchen
    }

    let game: Game
    let coat: String
    /// A bundled picture decoded to at most `maxPixels`.
    let thumbnail: (_ name: String, _ maxPixels: Int) -> UIImage?

    public init(
      game: Game, coat: String, thumbnail: @escaping (_ name: String, _ maxPixels: Int) -> UIImage?
    ) {
      self.game = game
      self.coat = coat
      self.thumbnail = thumbnail
    }

    public var body: some View {
      let hero = thumbnail("Hero-\(coat)", 768).map(Image.init(uiImage:))
      switch game {
      case .whoKnows:
        PosterScene(
          tone: .honey, framing: .closeUp, hero: hero, prop: .note(symbol: "questionmark"))
      case .drawGuess:
        let painting = thumbnail("Item_frame-landscape", 512)
          .map { PosterScene.Prop.clay(Image(uiImage: $0)) }
        PosterScene(tone: .rose, framing: .seated, hero: hero, prop: painting)
      case .sudoku:
        PosterScene(
          tone: .honey, framing: .seated, hero: hero, prop: .note(symbol: "square.grid.3x3.fill"))
      case .shelf:
        PosterScene(
          tone: .rose, framing: .closeUp, hero: hero, prop: .note(symbol: "books.vertical.fill"))
      case .keys:
        PosterScene(tone: .honey, framing: .closeUp, hero: hero, prop: .note(symbol: "lock.fill"))
      case .checkers:
        PosterScene(
          tone: .rose, framing: .seated, hero: hero, prop: .note(symbol: "circle.grid.2x2.fill"))
      case .kitchen:
        let dish = thumbnail("Kitchen_dish-3", 512).map {
          PosterScene.Prop.clay(Image(uiImage: $0))
        }
        PosterScene(tone: .honey, framing: .seated, hero: hero, prop: dish)
      }
    }
  }
#endif
