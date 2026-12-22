import SwiftUI

/// The one question before a running tour ends, from the map and from the list.
struct EndTourAlert: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.alert("Einkauf beenden?", isPresented: $isPresented) {
            Button("Beenden", role: .destructive) {
                model.stopTour()
                model.router.open(.shopping)
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Abgehakte Artikel bleiben abgehakt.")
        }
    }
}
