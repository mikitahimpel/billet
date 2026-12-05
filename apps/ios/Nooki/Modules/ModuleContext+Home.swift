import FeatureShop
import SwiftUI

extension ModuleContext {
    /// The facts a module reads, taken from Home, with the app's Plus sheet behind its "See Ourio Plus".
    @MainActor
    static func home(_ state: HomeState, session: ServerSession?, plus: PlusModel?) -> ModuleContext {
        ModuleContext(
            partner: state.profile.couple.knownName(of: state.otherPartner),
            paired: session?.isPaired == true,
            events: state.events,
            invite: { state.showsProfile = true },
            plusSheet: {
                guard let plus else { return AnyView(EmptyView()) }
                return AnyView(PlusSheet(
                    model: plus, shop: state.shop, petName: state.petName, avatar: state.coatAvatarName,
                    placement: .games))
            })
    }
}

/// A module whose sheet is up, as a sheet item.
struct OpenModule: Identifiable {
    let key: String
    var id: String { key }
}
