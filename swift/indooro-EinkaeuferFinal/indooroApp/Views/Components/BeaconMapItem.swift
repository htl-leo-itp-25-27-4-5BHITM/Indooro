import IndooroModels
import SwiftUI

struct BeaconMapItem: View {
    let beacon: IndooroBeacon
    let pixelsPerMeter: Double

    private var statusColor: Color {
        if beacon.distance <= 0 { return .gray.opacity(0.55) }
        if beacon.distance < 2.0 { return .green }
        return .orange
    }

    var body: some View {
        ZStack {
            if beacon.distance > 0 && beacon.distance < 10 {
                Circle()
                    .stroke(statusColor.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                    .frame(
                        width: CGFloat(beacon.distance * pixelsPerMeter * 2),
                        height: CGFloat(beacon.distance * pixelsPerMeter * 2)
                    )
            }

            Circle()
                .fill(.thinMaterial)
                .frame(width: 20, height: 20)
                .overlay(
                    Circle()
                        .stroke(statusColor.opacity(0.35), lineWidth: 1)
                )

            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: IndooroTokens.FontSize.value12px, weight: .semibold))
                .foregroundStyle(statusColor.opacity(0.8))
                .shadow(color: statusColor.opacity(0.22), radius: 2, y: 1)

        }
        // Beacon names are developer information: shoppers never see them on the map, and they would cover shelf names.
        .accessibilityHidden(true)
    }
}
