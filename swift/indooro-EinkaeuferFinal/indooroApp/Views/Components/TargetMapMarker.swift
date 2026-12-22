import SwiftUI

/// Pin of the searched product; its tip is the target point.
struct TargetMapMarker: View {
    static let size = CGSize(width: 30, height: 38)

    var body: some View {
        PinShape()
            .fill(Theme.Colors.route)
            .overlay(PinShape().stroke(Theme.Colors.markerRing, lineWidth: 2))
            .overlay(alignment: .top) {
                Circle()
                    .fill(Theme.Colors.markerRing)
                    .frame(width: 10, height: 10)
                    .padding(.top, (Self.size.width - 10) / 2)
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
    }

    private nonisolated struct PinShape: Shape {
        func path(in rect: CGRect) -> Path {
            let radius = rect.width / 2
            let center = CGPoint(x: rect.midX, y: rect.minY + radius)
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addArc(center: center, radius: radius, startAngle: .degrees(140), endAngle: .degrees(40), clockwise: false)
            path.closeSubpath()
            return path
        }
    }
}
