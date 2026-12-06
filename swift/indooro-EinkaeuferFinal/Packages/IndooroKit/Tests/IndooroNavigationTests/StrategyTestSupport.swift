import Foundation
import IndooroModels
import IndooroNavigationTestKit
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// A 12 x 12 m empty room with four beacons around the centre (5.5, 5.5): the smallest layout on which
/// trilateration is well defined. Hand-made for tests (simulated, not a measurement).
enum SquareRoom {
    static let centre = SIMD2<Float>(5.5, 5.5)
    static let beaconPoints: [String: SIMD2<Float>] = [
        "B1": SIMD2(2.5, 2.5), "B2": SIMD2(8.5, 2.5), "B3": SIMD2(2.5, 8.5), "B4": SIMD2(8.5, 8.5),
    ]

    static func layout() throws -> LayoutData {
        let beacons = beaconPoints.sorted { $0.key < $1.key }.enumerated().map { index, entry in
            """
            {"id": \(900 + index), "type": "beacon", "beaconId": "\(entry.key)",
             "beaconUUID": "11111111-2222-3333-4444-555555555555", "beaconMajor": 1, "beaconMinor": \(index + 1),
             "x": \(entry.value.x), "y": \(entry.value.y)}
            """
        }.joined(separator: ",")
        let json = "{\"shopName\": \"Quadratraum\", \"gridSize\": {\"width\": 12, \"height\": 12}, \"elements\": [\(beacons)]}"
        return try JSONDecoder().decode(LayoutData.self, from: Data(json.utf8))
    }

    static func context(config: StabilizedNavigationConfig = .default) throws -> PositioningStrategyContext {
        PositioningStrategyContext(layout: try layout(), config: config)
    }

    /// Ranging observations of all four beacons for a device standing at `point` (accuracy = true distance).
    static func ranging(at point: SIMD2<Float>, t: TimeInterval, only: [String]? = nil) -> [BeaconObservation] {
        beaconPoints.sorted { $0.key < $1.key }.compactMap { name, position in
            if let only, !only.contains(name) { return nil }
            let distance = Double(simd_length(position - point))
            return BeaconObservation(
                t: t, beacon: name, source: .ranging, rssi: -60,
                accuracy: distance, proximity: distance < 4 ? .near : .far
            )
        }
    }
}
