import IndooroModels
import Observation
import SwiftUI

/// Reiter der App.
enum AppSection: Hashable {
    case start
    case planning
    case recipes
    case shopping
    case map
}

/// Selected tab and what is presented across tabs (design.md D2, decision 1 of rebuild-ios-shopper-experience).
/// Views open tabs with `open(_:)`; everything that touches a store goes through an intent of `AppModel`.
@Observable
@MainActor
final class AppRouter {
    nonisolated deinit {}

    var selectedSection: AppSection = .start
    /// The map tab shows the store picker instead of the floor plan.
    var isStorePickerPresented = true
    var isStudySessionPresented = false
    /// Produkt, das die Karte hervorhebt. Only `AppModel` changes it, because the route follows it.
    var targetProduct: Product? {
        didSet { targetGuidance.targetChanged(to: targetProduct) }
    }
    /// Whether the shopper started the route to `targetProduct`.
    var targetGuidance = TargetGuidance()
    /// Aenderung loest auf der Karte das Oeffnen des letzten Store-Layouts aus.
    var pendingLastStoreLayoutOpenRequest: UUID?
    var pendingShoppingImportPackage: ShoppingTransferPackage?
    var shoppingImportErrorMessage: String?

    func open(_ section: AppSection) {
        selectedSection = section
    }

    /// Zeigt `product` auf der Karte.
    func showOnMap(_ product: Product) {
        withAnimation {
            targetProduct = product
            selectedSection = .map
        }
    }

    /// Karte fuer einen gestarteten Einkauf: kein Einzelziel, letztes Store-Layout oeffnen.
    func openMapForShoppingSession() {
        withAnimation {
            targetProduct = nil
            pendingLastStoreLayoutOpenRequest = UUID()
            selectedSection = .map
        }
    }

    /// Eingehende Einkaufsliste (`onOpenURL`): Ergebnis merken und den Einkaufs-Reiter oeffnen.
    func receiveShoppingTransfer(_ result: Result<ShoppingTransferPackage, any Error>) {
        switch result {
        case .success(let package):
            pendingShoppingImportPackage = package
            shoppingImportErrorMessage = nil
        case .failure(let error):
            pendingShoppingImportPackage = nil
            shoppingImportErrorMessage = error.localizedDescription
        }
        selectedSection = .shopping
    }
}
