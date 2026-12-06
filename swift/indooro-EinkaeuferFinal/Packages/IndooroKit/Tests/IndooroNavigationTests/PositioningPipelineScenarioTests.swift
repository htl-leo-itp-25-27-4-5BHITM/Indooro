import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects: scenarios of "RSSI samples are windowed and filtered per beacon" and
/// "Positioning pipeline parameters have documented defaults".
final class PositioningPipelineScenarioTests: XCTestCase {
    /// Scenario "Five noisy samples": -70, -72, -90, -71, -55 -> -90 and -55 dropped, mean of -72, -71, -70 = -71 used.
    func testFiveNoisySamplesDropMinAndMaxAndUseTheMeanOfTheRest() {
        let config = StabilizedNavigationConfig.default
        let store = BeaconMeasurementStore(config: config.beacon)
        store.syncBeacons([(name: "B1", point: SIMD2<Float>(0, 0))], referenceRSSI: [:])
        var samples = RSSISampleBuffer()
        for (index, rssi) in [-70, -72, -90, -71, -55].enumerated() {
            samples.record(name: "B1", rssi: rssi, timestamp: 100 + Double(index) * 0.05, txPower: nil)
        }
        let pipeline = PositioningPipeline(
            store: store,
            graph: IndoorGraph(nodes: [], edges: []),
            bounds: CGRect(x: 0, y: 0, width: 12, height: 12),
            config: config
        )
        _ = pipeline.tick(beaconNames: ["B1"], samples: samples, at: 100.3)
        guard let measurement = store.measurement(beaconName: "B1", source: .rssi) else {
            return XCTFail("no RSSI measurement was stored for B1")
        }
        // The first value seeds the per-beacon filter, so the stored distance is the one of the window mean (default reference -72).
        XCTAssertEqual(measurement.rssi, -71)
        let expected = pow(10.0, (-72.0 - -71.0) / (10.0 * 2.8))
        XCTAssertEqual(measurement.distanceMeters, expected, accuracy: 1e-6)
        // Without the drop the mean would be -71.6 and the distance clearly different.
        let untrimmed = pow(10.0, (-72.0 - -71.6) / (10.0 * 2.8))
        XCTAssertGreaterThan(abs(measurement.distanceMeters - untrimmed), 0.01)
    }

    /// Scenario "Removed tuning values are gone": no property of the config tree names a removed tuning value.
    /// Name-based: it checks property names by reflection, so a removed value re-added under an unrelated name is not caught.
    func testNoRemovedTuningValueExistsInTheConfigTree() {
        var labels: [String] = []
        func collect(_ value: Any, path: String) {
            for child in Mirror(reflecting: value).children {
                guard let label = child.label else { continue }
                labels.append(path + "." + label)
                collect(child.value, path: path + "." + label)
            }
        }
        collect(StabilizedNavigationConfig.default, path: "config")
        XCTAssertGreaterThan(labels.count, 30, "the config tree was not walked: \(labels.count) properties")
        // display update interval, display smoothing, iBeacon accuracy blend, accuracy jump clamp, map-matcher weight,
        // prediction, reroute cooldown, minimum reroute movement, route replacement relevance.
        let removed = ["displayupdate", "displaysmoothing", "accuracyblend", "jumpclamp", "mapmatcher", "prediction",
                       "cooldown", "minrerouteMovement", "minreroutedistance", "routereplacement", "relevance"]
        for label in labels {
            let lower = label.lowercased()
            for word in removed {
                XCTAssertFalse(lower.contains(word.lowercased()), "\(label) looks like the removed tuning value '\(word)'")
            }
        }
        // The walk sees the values that stay (guards against a vacuous check).
        XCTAssertTrue(labels.contains("config.beacon.positionHoldSeconds"))
        XCTAssertTrue(labels.contains("config.route.offRouteHoldSeconds"))
    }
}
