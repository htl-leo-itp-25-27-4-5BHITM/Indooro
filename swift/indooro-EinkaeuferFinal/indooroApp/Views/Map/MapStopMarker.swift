import SwiftUI

/// Numbered tour stop on the map.
struct MapStopMarker: View {
    let number: Int
    let isActive: Bool

    /// Grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var unit: CGFloat = 1

    static func diameter(isActive: Bool) -> CGFloat { isActive ? 32 : 28 }

    var body: some View {
        Text(verbatim: "\(number)")
            .font(.system(size: (isActive ? 16 : 14) * unit, weight: .bold))
            .foregroundStyle(isActive ? Theme.Colors.markerRing : Theme.Colors.route)
            .frame(width: Self.diameter(isActive: isActive) * unit, height: Self.diameter(isActive: isActive) * unit)
            .background(isActive ? Theme.Colors.route : Theme.Colors.markerRing, in: Circle())
            .overlay(Circle().strokeBorder(isActive ? Theme.Colors.markerRing : Theme.Colors.route, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
}
