import SwiftUI

/// Numbered tour stop on the map.
struct MapStopMarker: View {
    let number: Int
    let isActive: Bool

    /// Grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var unit: CGFloat = 1

    /// Larger markers would cover the map.
    static let maximumUnit: CGFloat = 1.25

    static func diameter(isActive: Bool) -> CGFloat { isActive ? 32 : 28 }

    var body: some View {
        Text(verbatim: "\(number)")
            .font((isActive ? Font.callout : Font.footnote).weight(.bold))
            .minimumScaleFactor(0.5)
            .foregroundStyle(isActive ? Theme.Colors.markerRing : Theme.Colors.route)
            .frame(width: Self.diameter(isActive: isActive) * min(unit, Self.maximumUnit),
                   height: Self.diameter(isActive: isActive) * min(unit, Self.maximumUnit))
            .background(isActive ? Theme.Colors.route : Theme.Colors.markerRing, in: Circle())
            .overlay(Circle().strokeBorder(isActive ? Theme.Colors.markerRing : Theme.Colors.route, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
}
