import FeaturePuzzles
import FeatureShop
import KitchenInterface
import RoomInterface
import SwiftUI

/// The kitchen's sheet over Home, and the table kept open while the kitchen is on. A visit chosen in the sheet opens
/// the kitchen corner once the sheet is down, on the World tab.
struct KitchenPresenting: ViewModifier {
    let state: HomeState
    let room: any RoomControlling
    let session: ServerSession?
    @Environment(PlusModel.self) private var plus: PlusModel?

    @Environment(\.scenePhase) private var scenePhase
    @State private var pending: KitchenVisit?

    private var open: Binding<Bool> {
        Binding(get: { state.kitchenOn && state.kitchenOpen }, set: { state.kitchenOpen = $0 })
    }

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: open, onDismiss: visit) {
                KitchenSheet(state: state) { pending = $0 }
            }
            .task(id: Connection(on: state.kitchenOn, paired: session?.isPaired == true)) { connect() }
            #if DEBUG
            .task {
                guard let visit = KitchenLaunch.visit else { return }
                // After the room has loaded, as a tap would come.
                try? await Task.sleep(for: .seconds(6))
                pending = visit
                self.visit()
            }
            #endif
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { state.kitchen.refresh() }
            }
    }

    private struct Connection: Equatable {
        let on: Bool
        let paired: Bool
    }

    private func connect() {
        state.kitchen.reply = { [room] reply in room.kitchen(reply) }
        guard state.kitchenOn else {
            state.kitchen.disconnect()
            return
        }
        state.kitchen.disconnect()
        let client = session?.puzzleClient() ?? .local(LocalPuzzles.shared)
        state.kitchen.connect(client, me: session?.puzzlePlayer ?? LocalPuzzleRounds.me)
    }

    private func visit() {
        guard let visit = pending else { return }
        pending = nil
        let partner = state.profile.couple.catPair == nil ? nil : state.partnerWords.sentenceStart
        state.tab = .world
        // What Plus brings counts as the pair's for this dish: taken now, so a dish started under Plus is finished even
        // if Plus ends while it cooks.
        let gate = session?.playAccess.state.kitchenGate ?? KitchenGate()
        let plusOffered = plus.map { !$0.hasPlus && $0.entry != .hidden } ?? false
        room.cook(KitchenOrder(
            visit: visit, owned: gate.usable(owned: state.ownedAppliances), partner: partner, plusOffered: plusOffered))
    }
}
