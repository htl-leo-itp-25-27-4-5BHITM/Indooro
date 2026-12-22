import SwiftUI

/// One-metre grid of the floor, for diagnosis only.
struct GridLines: View {
    let step: Double
    let columns: Int
    let rows: Int

    var body: some View {
        Path { path in
            let width = CGFloat(Double(columns) * step), height = CGFloat(Double(rows) * step)
            for index in 0...max(0, columns) {
                let x = CGFloat(Double(index) * step)
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: height))
            }
            for index in 0...max(0, rows) {
                let y = CGFloat(Double(index) * step)
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: width, y: y))
            }
        }
        .stroke(Theme.Colors.controlOutline.opacity(0.3), style: StrokeStyle(lineWidth: 0.5, dash: [3, 5]))
    }
}
