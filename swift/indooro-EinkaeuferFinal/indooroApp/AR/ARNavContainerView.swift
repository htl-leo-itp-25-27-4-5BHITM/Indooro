import SwiftUI
#if canImport(simd)
import simd
#endif

struct ARRouteContainerView: View {
    @ObservedObject var beaconManager: BeaconManager
    @ObservedObject var navigationSession: NavigationSession
    // TODO: Übergib hier ein echtes Alignment aus QR/Beacon/Manual-Align statt nil.
    let manualAlignment: ARMapAlignment?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var hudModel = ARNavigationHUDModel()

    init(beaconManager: BeaconManager, navigationSession: NavigationSession, manualAlignment: ARMapAlignment? = nil) {
        self.beaconManager = beaconManager
        self.navigationSession = navigationSession
        self.manualAlignment = manualAlignment
    }

    var body: some View {
        ZStack(alignment: .top) {
            ARRouteViewRepresentable(
                route: navigationSession.navigationRoute,
                userPosition: beaconManager.userPosition,
                isLowConfidence: navigationSession.isLowConfidence,
                manualCalibrationEvent: beaconManager.manualCalibrationEvent,
                hudModel: hudModel,
                manualAlignment: manualAlignment
            )
            .ignoresSafeArea()

            VStack(spacing: IndooroTokens.Spacing.value10px) {
                HStack {
                    Button("Schließen") {
                        dismiss()
                    }
                    .font(.headline)
                    .padding(.horizontal, IndooroTokens.Spacing.value14px)
                    .padding(.vertical, IndooroTokens.Spacing.value8px)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())

                    Spacer()
                }

                if let trackingMessage = hudModel.trackingMessage {
                    Text(trackingMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, IndooroTokens.Spacing.value12px)
                        .padding(.vertical, IndooroTokens.Spacing.value8px)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(hudModel.dimOverlay ? Color.orange.opacity(0.85) : IndooroTokens.Color.paletteHex000.opacity(0.55))
                        .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value10px, style: .continuous))
                }

                if let nextTurn = hudModel.nextTurnDistanceText {
                    Text(nextTurn)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, IndooroTokens.Spacing.value14px)
                        .padding(.vertical, IndooroTokens.Spacing.value10px)
                        .background(Color.blue.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let routeDebug = hudModel.routeDebugText {
                    Text(routeDebug)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, IndooroTokens.Spacing.value10px)
                        .padding(.vertical, IndooroTokens.Spacing.value6px)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(IndooroTokens.Color.paletteHex000.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value8px, style: .continuous))
                }

                if beaconManager.userPosition != nil {
                    Button("AR neu ausrichten") {
                        beaconManager.calibrateAtCurrentEstimate()
                    }
                    .font(.headline)
                    .padding(.horizontal, IndooroTokens.Spacing.value14px)
                    .padding(.vertical, IndooroTokens.Spacing.value10px)
                    .background(
                        navigationSession.isLowConfidence
                            ? Color.orange.opacity(0.9)
                            : Color.blue.opacity(0.88)
                    )
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer()
            }
            .padding(.top, IndooroTokens.Spacing.value16px)
            .padding(.horizontal, IndooroTokens.Spacing.value16px)
        }
    }
}

struct ARRouteViewRepresentable: UIViewControllerRepresentable {
    let route: NavigationRoute
    let userPosition: CGPoint?
    let isLowConfidence: Bool
    let manualCalibrationEvent: ManualCalibrationEvent?
    @ObservedObject var hudModel: ARNavigationHUDModel
    let manualAlignment: ARMapAlignment?

    func makeUIViewController(context: Context) -> ARNavViewController {
        let controller = ARNavViewController(hudModel: hudModel, manualAlignment: manualAlignment)
        controller.updateRoute(
            route: route,
            userMapPoint: userPosition.map(SIMD2<Float>.init)
        )
        controller.updateExternalLowConfidence(isLowConfidence)
        if let manualCalibrationEvent {
            controller.applyManualCalibrationIfNeeded(
                revision: manualCalibrationEvent.revision,
                mapPoint: SIMD2<Float>(manualCalibrationEvent.mapPoint)
            )
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: ARNavViewController, context: Context) {
        uiViewController.setManualAlignment(manualAlignment)
        uiViewController.updateExternalLowConfidence(isLowConfidence)
        uiViewController.updateRoute(
            route: route,
            userMapPoint: userPosition.map(SIMD2<Float>.init)
        )
        if let manualCalibrationEvent {
            uiViewController.applyManualCalibrationIfNeeded(
                revision: manualCalibrationEvent.revision,
                mapPoint: SIMD2<Float>(manualCalibrationEvent.mapPoint)
            )
        }
    }
}
