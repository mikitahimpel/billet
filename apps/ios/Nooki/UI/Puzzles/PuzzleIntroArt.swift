import Design
import FeatureUs
import SwiftUI

/// The couple's own cat over a puzzle's start page, so the page isn't a card floating in empty space.
struct PuzzleIntroArt: View {
    let state: HomeState

    /// Twice the art's size at 3x, enough to stay sharp without decoding the full picture.
    private static let maxPixels = 512

    var body: some View {
        if let hero = state.thumbnail("Hero-\(state.coatName)", Self.maxPixels) {
            Image(uiImage: hero)
                .resizable()
                .scaledToFit()
                .frame(width: EmptyStateArt.size, height: EmptyStateArt.size)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
    }
}

/// A game's poster from the Us shelf as the art of its first page (`GameIntro`): the picture the pair
/// tapped to open it, at the template's size.
struct GameIntroPoster: View {
    let state: HomeState
    let game: GamePoster.Game

    var body: some View {
        GamePoster(game: game, coat: state.coatName, thumbnail: state.thumbnail)
            .corners(.card)
    }
}
