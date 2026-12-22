import IndooroModels
import SwiftUI

/// QR scanner as a sheet: sets the position from an anchor code, and offers to switch the store for a code of
/// another store.
struct AnchorScanning: ViewModifier {
    let model: AppModel
    @ObservedObject var storeContext: StoreContext
    @Binding var isPresented: Bool
    let onPositionSet: () -> Void

    @State private var statusMessage: String?
    /// Payload of a scan of another store; while set, an alert offers the switch.
    @State private var storeSwitchPayload: AnchorPayload?
    /// Scanned anchor that is set once the other store is loaded.
    @State private var pendingScan: PendingAnchorScan?

    func body(content: Content) -> some View {
        content
            .onChange(of: storeContext.activeStore?.id) { _, _ in resolvePendingScan() }
            .onChange(of: storeContext.selection) { _, selection in
                if case .failed = selection, pendingScan != nil {
                    pendingScan = nil
                    statusMessage = String(localized: "Filiale konnte nicht geladen werden.")
                }
            }
            .onChange(of: isPresented) { _, presented in
                if presented {
                    statusMessage = nil
                    pendingScan = nil
                }
            }
            .sheet(isPresented: $isPresented) { scanner }
    }

    private var scanner: some View {
        AnchorScannerView(
            statusMessage: statusMessage,
            onPayload: handle,
            onClose: {
                pendingScan = nil
                isPresented = false
            }
        )
        .presentationDetents([.large])
        .alert(
            storeSwitchTitle,
            isPresented: Binding(
                get: { storeSwitchPayload != nil },
                set: { if !$0 { storeSwitchPayload = nil } }
            )
        ) {
            if let target = storeSwitchTarget {
                Button("Wechseln") {
                    // The scan is set after the store loaded; the scanner stays open until then.
                    if let payload = storeSwitchPayload { pendingScan = PendingAnchorScan(payload: payload) }
                    storeSwitchPayload = nil
                    statusMessage = String(localized: "Filiale wird geladen …")
                    model.selectStore(target)
                }
                Button("Abbrechen", role: .cancel) { storeSwitchPayload = nil }
            } else {
                Button("OK", role: .cancel) { storeSwitchPayload = nil }
            }
        } message: {
            if storeSwitchTarget == nil { Text("Bitte wechsle zuerst in die passende Filiale.") }
        }
    }

    private var storeSwitchTarget: MobileStoreSummary? {
        guard let code = storeSwitchPayload?.storeCode else { return nil }
        return storeContext.stores.first { $0.storeCode.lowercased() == code.lowercased() }
    }

    private var storeSwitchTitle: String {
        if let target = storeSwitchTarget {
            return String(localized: "Dieser Code gehört zu \(target.name). Wechseln?")
        }
        return String(localized: "Dieser Code gehört zu einer anderen Filiale.")
    }

    private func handle(_ text: String) {
        // While the switch is offered or the other store loads, further scans (often the same code) are ignored.
        guard storeSwitchPayload == nil, pendingScan == nil else { return }
        let outcome = AnchorPayload.resolve(
            text,
            activeStoreCode: storeContext.activeStore?.storeCode,
            anchors: storeContext.floor.elements.filter(\.isAnchor)
        )
        if case .storeMismatch = outcome {
            statusMessage = nil
            storeSwitchPayload = AnchorPayload.parse(text)
        } else {
            apply(outcome)
        }
    }

    private func resolvePendingScan() {
        guard let pending = pendingScan else { return }
        guard isPresented else {
            pendingScan = nil
            return
        }
        guard let outcome = pending.resolve(
            activeStoreCode: storeContext.activeStore?.storeCode,
            anchors: storeContext.floor.elements.filter(\.isAnchor)
        ) else { return }
        pendingScan = nil
        apply(outcome)
    }

    private func apply(_ outcome: AnchorScanOutcome) {
        if case .setPosition(_, let point) = outcome {
            statusMessage = nil
            model.beaconManager.setManualUserPosition(CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)), source: .anchor)
            onPositionSet()
            isPresented = false
        } else {
            statusMessage = String(localized: "Unbekannter Code – bitte anderen Code scannen")
        }
    }
}
