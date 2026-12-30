import FeatureRecap
import FeatureShop
import GamesInterface
import SwiftUI

/// The weekly recap's sheet, with the app's Plus sheet behind its "See Ourio Plus".
struct UsRecapSheet: View {
    let state: HomeState
    let model: RecapModel

    @Environment(PlusModel.self) private var plus: PlusModel?

    var body: some View {
        RecapSheet(model: model, cat: state.petName, gameTitle: { MiniGame(rawValue: $0)?.title }) { plusSheet }
    }

    private var plusSheet: AnyView {
        guard let plus else { return AnyView(EmptyView()) }
        return AnyView(PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .recap))
    }
}
