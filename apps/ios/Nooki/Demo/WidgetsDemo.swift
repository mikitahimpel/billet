#if DEBUG
import SwiftUI

/// Opens Settings' widget gallery, Lock Screen included, once Home is up, when `-uitestWidgets YES` is passed: for
/// stills of the widgets without a trip through Settings. Compiled in Debug builds only.
struct WidgetsDemoSheet: ViewModifier {
    @State private var shows = UserDefaults.standard.bool(forKey: "uitestWidgets")

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $shows) {
                NavigationStack { WidgetsGalleryView() }
            }
    }
}
#endif
