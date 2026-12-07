import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Test-target copy of the shelf-crossing count (map-matching task 1.3). Moved to `NavigationReplay` in group 5.
func shelfCrossingCount(points: [SIMD2<Float>], graph: IndoorGraph, gridWidth: Int, gridHeight: Int) -> Int {
    var count = 0
    for (a, b) in zip(points, points.dropFirst()) {
        let length = simd_length(b - a)
        let samples = max(1, Int((length / 0.25).rounded(.up)))
        var crosses = false
        for index in 0...samples {
            let p = a + (b - a) * (Float(index) / Float(samples))
            let x = Int(p.x.rounded(.down)), y = Int(p.y.rounded(.down))
            guard x >= 0, y >= 0, x < gridWidth, y < gridHeight else { continue }
            if graph.node(id: y * gridWidth + x) == nil { crosses = true; break }
        }
        if crosses { count += 1 }
    }
    return count
}
