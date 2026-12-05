import Foundation
import IndooroModels
import IndooroNavigationTestKit
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

// Lives in the test target: `BeaconAnchorMeasurement.init` is internal to IndooroNavigation
// and the shared test kit only uses public API.
extension SyntheticWalk {
    /// Beacon-Distanzen (mit Rauschen) zur Wahrheitsposition; fuer BeaconPositionSolver-Tests.
    func beaconMeasurements(
        at truthPoint: SIMD2<Float>,
        beacons: [(name: String, point: SIMD2<Float>)],
        rng: inout SplitMix64
    ) -> [BeaconAnchorMeasurement] {
        beacons.compactMap { beacon in
            if dropoutProbability > 0, rng.nextUnit() < dropoutProbability { return nil }
            let distance = simd_length(beacon.point - truthPoint)
                + Float(rng.nextGaussian(sigma: noiseSigmaMeters))
            return BeaconAnchorMeasurement(
                beaconName: beacon.name,
                anchorPoint: beacon.point,
                distanceMeters: max(0.1, distance),
                quality: 1,
                ageSeconds: 0
            )
        }
    }
}
