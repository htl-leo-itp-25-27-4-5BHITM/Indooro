import SwiftUI
import AVFoundation
import VisionKit

/// Kamera-Scanner fuer QR-Anker. Liefert jeden neu erkannten Code als Text an `onPayload`.
/// Auf Geraeten ohne Scanner oder ohne Kamerazugriff erscheint ein Hinweis; in DEBUG
/// kann stattdessen ein Payload eingefuegt werden, der denselben Weg nimmt.
struct AnchorScannerView: View {
    /// Hinweis aus dem letzten Scan (z. B. unbekannter Code); der Scanner bleibt offen.
    let statusMessage: String?
    let onPayload: (String) -> Void
    let onClose: () -> Void

    @State private var cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @ScaledMetric(relativeTo: .title) private var fallbackIconSize: CGFloat = 48
    #if DEBUG
    @State private var debugPayload = ""
    @FocusState private var debugPayloadFocused: Bool
    #endif

    private static let unavailableText = "Der QR-Scanner ist auf diesem Gerät nicht verfügbar."
    private static let cameraDeniedText = "Kamerazugriff ist ausgeschaltet. Du kannst ihn in den iPhone-Einstellungen erlauben."

    var body: some View {
        VStack(spacing: IndooroTokens.Spacing.value16px) {
            scannerArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let statusMessage {
                Text(statusMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, IndooroTokens.Spacing.value16px)
            }

            Button("Schließen", action: onClose)
                .buttonStyle(.borderedProminent)
                .padding(.bottom, IndooroTokens.Spacing.value8px)
        }
        .padding(.top, IndooroTokens.Spacing.value16px)
        .padding(.horizontal, IndooroTokens.Spacing.value16px)
        .task {
            guard cameraStatus == .notDetermined else { return }
            _ = await AVCaptureDevice.requestAccess(for: .video)
            cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        }
    }

    @ViewBuilder
    private var scannerArea: some View {
        if cameraStatus == .denied || cameraStatus == .restricted {
            fallback(message: Self.cameraDeniedText)
        } else if cameraStatus == .notDetermined {
            ProgressView()
        } else if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
            QRScannerRepresentable(onPayload: onPayload)
                .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value18px, style: .continuous))
        } else {
            fallback(message: Self.unavailableText)
        }
    }

    @ViewBuilder
    private func fallback(message: String) -> some View {
        VStack(spacing: IndooroTokens.Spacing.value16px) {
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: fallbackIconSize, weight: .regular))
                .foregroundStyle(Color.a11ySecondaryText)

            Text(message)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.a11ySecondaryText)

            #if DEBUG
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
                TextField("Payload einfügen", text: $debugPayload, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .lineLimit(1...3)
                    .accessibilityIdentifier("debugPayloadField")
                    .focused($debugPayloadFocused)

                Button("Übernehmen") {
                    let text = debugPayload.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    debugPayloadFocused = false
                    onPayload(text)
                }
                .buttonStyle(.bordered)
                .disabled(debugPayload.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, IndooroTokens.Spacing.value8px)
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, IndooroTokens.Spacing.value16px)
    }
}

/// UIKit-Bruecke zu VisionKit: nur QR-Codes, Treffer werden einmal je erkanntem Item gemeldet.
private struct QRScannerRepresentable: UIViewControllerRepresentable {
    let onPayload: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPayload: onPayload)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !controller.isScanning else { return }
        try? controller.startScanning()
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        nonisolated deinit {}

        private let onPayload: (String) -> Void

        init(onPayload: @escaping (String) -> Void) {
            self.onPayload = onPayload
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                guard case .barcode(let barcode) = item,
                      let payload = barcode.payloadStringValue else {
                    continue
                }
                onPayload(payload)
            }
        }
    }
}
