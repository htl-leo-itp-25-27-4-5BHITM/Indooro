import XCTest
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects D3: per-beacon reference RSSI precedence (layout, frame byte, advertised level, default).
final class ReferenceRSSITests: XCTestCase {
    private let fallback = -72.0

    private func select(layout: Double? = nil, byte: Int? = nil, level: Double? = nil) -> Double {
        ReferenceRSSI.select(layout: layout, advertisedByte: byte, advertisedLevel: level, default: fallback)
    }

    func testPrecedenceTable() {
        // layout, byte, level -> expected
        let rows: [(Double?, Int?, Double?, Double)] = [
            (-59, -65, -4, -59),      // registry value wins
            (nil, -59, -4, -59),      // byte beats advertised level
            (nil, nil, -4, -4),       // advertised level beats default
            (nil, nil, nil, -72),     // default only when nothing else exists
            (-59, nil, nil, -59),
            (-59, -65, nil, -59),
        ]
        for (layout, byte, level, expected) in rows {
            XCTAssertEqual(select(layout: layout, byte: byte, level: level), expected, "layout \(String(describing: layout)) byte \(String(describing: byte)) level \(String(describing: level))")
        }
    }

    func testInvalidBytesAreIgnored() {
        XCTAssertEqual(select(byte: 0), -72)
        XCTAssertEqual(select(byte: 127), -72)
        XCTAssertEqual(select(byte: -19), -72)
        XCTAssertEqual(select(byte: -101), -72)
        XCTAssertEqual(select(byte: -100), -100)
        XCTAssertEqual(select(byte: -20), -20)
        // An invalid byte falls through to the advertised level, not to the default.
        XCTAssertEqual(select(byte: 0, level: -8), -8)
        XCTAssertFalse(ReferenceRSSI.isValidMeasuredPower(0))
        XCTAssertFalse(ReferenceRSSI.isValidMeasuredPower(127))
        XCTAssertTrue(ReferenceRSSI.isValidMeasuredPower(-59))
    }

    func testInvalidLayoutValueFallsThrough() {
        XCTAssertEqual(select(layout: 0, byte: -61), -61)
        XCTAssertEqual(select(layout: .nan, byte: nil), -72)
    }

    func testReferenceRSSIConvertsToOneMeter() {
        let config = StabilizedNavigationConfig.default.beacon
        let reference = select(byte: -59)
        XCTAssertEqual(PositioningPipeline.rssiDistance(rssi: -59, txPower: reference, config: config), 1.0, accuracy: 1e-6)
        // The default reference would call the same RSSI much closer: 10^((-72 + 59) / 28) = 0.34 m, clamped to 0.35 m.
        XCTAssertEqual(PositioningPipeline.rssiDistance(rssi: -59, txPower: -72, config: config), 0.35, accuracy: 1e-6)
    }

    func testBufferKeepsOnlyValidMeasuredPower() {
        var buffer = RSSISampleBuffer()
        buffer.record(name: "B1", rssi: -70, timestamp: 1, txPower: nil, measuredPower: -59)
        buffer.record(name: "B1", rssi: -70, timestamp: 2, txPower: nil, measuredPower: 0)
        XCTAssertEqual(buffer.measuredPower["B1"], -59)
        buffer.removeAll()
        XCTAssertNil(buffer.measuredPower["B1"])
    }

    func testPipelineUsesLayoutReferenceOverFrameByteAndDefault() {
        let config = StabilizedNavigationConfig.default
        func distance(layout: Double?, byte: Int?) -> Double {
            let store = BeaconMeasurementStore(config: config.beacon)
            store.syncBeacons([(name: "B1", point: SIMD2<Float>(0, 0))], referenceRSSI: layout.map { ["B1": $0] } ?? [:])
            var samples = RSSISampleBuffer()
            for index in 0..<5 {
                samples.record(name: "B1", rssi: -70, timestamp: 100 + Double(index) * 0.05, txPower: nil, measuredPower: byte)
            }
            let graph = IndoorGraph(nodes: [], edges: [])
            let pipeline = PositioningPipeline(store: store, graph: graph, bounds: CGRect(x: 0, y: 0, width: 12, height: 12), config: config)
            _ = pipeline.tick(beaconNames: ["B1"], samples: samples, at: 100.3)
            return store.measurement(beaconName: "B1", source: .rssi)?.distanceMeters ?? -1
        }
        let withLayout = distance(layout: -59, byte: -65)
        let withByte = distance(layout: nil, byte: -65)
        let withDefault = distance(layout: nil, byte: nil)
        XCTAssertEqual(withLayout, pow(10, (-59.0 + 70.0) / 28.0), accuracy: 1e-6)
        XCTAssertEqual(withByte, pow(10, (-65.0 + 70.0) / 28.0), accuracy: 1e-6)
        XCTAssertEqual(withDefault, pow(10, (-72.0 + 70.0) / 28.0), accuracy: 1e-6)
        XCTAssertGreaterThan(withLayout, withByte)
        XCTAssertGreaterThan(withByte, withDefault)
    }

    func testNonRepresentableLayoutPowerIsSkipped() {
        XCTAssertEqual(select(layout: 1e30, byte: -59), -59)
        XCTAssertEqual(select(layout: -1e30, byte: -59), -59)
        XCTAssertEqual(select(layout: .infinity, byte: -59), -59)
        XCTAssertEqual(select(layout: .nan, byte: -59), -59)
        XCTAssertEqual(select(layout: -60, byte: -59), -60)
    }
}
