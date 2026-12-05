import FeatureQuiz
import FeatureShop
import SwiftUI

/// The couple quiz's sheet, with the app's Plus sheet behind its "See Ourio Plus".
struct UsQuizSheet: View {
    let state: HomeState
    let model: QuizModel
    let partner: String?

    @Environment(PlusModel.self) private var plus: PlusModel?

    var body: some View {
        QuizSheet(model: model, partner: partner) { plusSheet }
    }

    private var plusSheet: AnyView {
        guard let plus else { return AnyView(EmptyView()) }
        return AnyView(PlusSheet(
            model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
            placement: .report, listsReading: true))
    }
}
