import SwiftUI

/// How the position marker looks, from source and trust only. Shapes differ, not only colours.
enum ShopperMarkerStyle: Equatable {
    /// Solid blue dot with white ring and halo.
    case beacon
    /// Greyed dot with dashed ring.
    case beaconUntrusted
    /// Solid ink dot with white ring: the shopper's tap or scanned QR code.
    case ownInput
    /// Purple dashed ring with „SIM“ tag.
    case simulated

    init(_ position: ShopperPosition) {
        switch position.source {
        case .beacon: self = position.isTrusted ? .beacon : .beaconUntrusted
        case .manual, .anchor: self = .ownInput
        case .simulated: self = .simulated
        }
    }
}

struct UserLocationMarker: View {
    let style: ShopperMarkerStyle
    /// nil = no reliable heading, no arrow.
    var headingRadians: Float?

    var body: some View {
        ZStack {
            switch style {
            case .beacon:
                Circle().fill(Theme.Colors.route.opacity(0.18)).frame(width: 44, height: 44)
                if let headingRadians {
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.Colors.route)
                        .offset(y: -18)
                        .rotationEffect(.radians(Double(-headingRadians)))
                }
                dot(Theme.Colors.route)
            case .beaconUntrusted:
                dashedRing(Theme.Colors.controlOutline)
                dot(Theme.Colors.controlOutline)
            case .ownInput:
                dot(Theme.Colors.markerInk)
            case .simulated:
                Circle().fill(Theme.Colors.markerRing).frame(width: 28, height: 28)
                dashedRing(Theme.Colors.simulated)
                Circle().fill(Theme.Colors.simulated).frame(width: 12, height: 12)
                Text(verbatim: "SIM")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.Colors.markerRing)
                    .padding(.horizontal, 4)
                    .background(Theme.Colors.simulated, in: Capsule())
                    .offset(y: 24)
            }
        }
    }

    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 20, height: 20)
            .overlay(Circle().stroke(Theme.Colors.markerRing, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
    }

    private func dashedRing(_ color: Color) -> some View {
        Circle()
            .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
            .frame(width: 32, height: 32)
    }
}
