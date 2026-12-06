import XCTest
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects, requirement "RSSI samples are windowed and filtered per beacon", scenario "Five noisy samples".
final class RSSIWindowFilterTests: XCTestCase {
    private func tickOnce(_ rssis: [Int]) -> BeaconSourceMeasurement? {
        let config = StabilizedNavigationConfig.default
        let store = BeaconMeasurementStore(config: config.beacon)
        store.syncBeacons([(name: "B1", point: SIMD2<Float>(0, 0))], referenceRSSI: [:])
        var samples = RSSISampleBuffer()
        for rssi in rssis {
            samples.record(name: "B1", rssi: rssi, timestamp: 100, txPower: nil)
        }
        let pipeline = PositioningPipeline(
            store: store,
            graph: IndoorGraph(nodes: [], edges: []),
            bounds: CGRect(x: 0, y: 0, width: 12, height: 12),
            config: config
        )
        _ = pipeline.tick(beaconNames: ["B1"], samples: samples, at: 100)
        return store.measurement(beaconName: "B1", source: .rssi)
    }

    func testFiveNoisySamplesDropMinAndMaxAndAverageTheRest() throws {
        let measurement = try XCTUnwrap(tickOnce([-70, -72, -90, -71, -55]))
        // -90 and -55 are dropped; the mean of -72, -71, -70 is -71 (all five would give -71.6).
        XCTAssertEqual(measurement.rssi, -71)
        // The first filter update passes the average through; default reference -72 dBm, exponent 2.8.
        XCTAssertEqual(measurement.distanceMeters, pow(10, (-72.0 + 71.0) / 28.0), accuracy: 1e-6)
        let allFive = pow(10, (-72.0 + 71.6) / 28.0)
        XCTAssertNotEqual(measurement.distanceMeters, allFive, accuracy: 1e-4)
        // Quality uses the three kept samples: stability from their deviation, count 3/6, freshness 1.
        let deviation = (2.0 / 3.0).squareRoot()
        let expected = 0.42 * (1 - deviation / 9.0) + 0.33 * 0.5 + 0.25
        XCTAssertEqual(Double(measurement.quality), expected, accuracy: 1e-5)
    }

    func testFewerThanFiveSamplesAreNotTrimmed() throws {
        // -70, -90, -72, -71: four samples, nothing dropped, mean -75.75.
        let measurement = try XCTUnwrap(tickOnce([-70, -90, -72, -71]))
        XCTAssertEqual(measurement.distanceMeters, pow(10, (-72.0 + 75.75) / 28.0), accuracy: 1e-6)
    }
}
