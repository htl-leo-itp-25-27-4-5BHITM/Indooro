import Foundation
import IndooroNavigation
import XCTest
@testable import IndooroReplay

/// The committed simulated pair under `NavigationFixtures/device-offsets/` (EP-08 generator, origin `simulated`).
/// Not a calibration of any real phone.
final class DeviceOffsetFixtureTests: XCTestCase {
    private var directory: URL {
        ReplayFixtures.navigationFixtures.appendingPathComponent("device-offsets", isDirectory: true)
    }

    private func input(_ name: String) throws -> DeviceOffsetInput {
        let text = try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
        return DeviceOffsetInput(name: name, lines: try NavigationRecordLine.parse(jsonl: text))
    }

    func testFitRecoversTheSimulatedOffset() throws {
        let fit = try DeviceRSSIOffsetEstimator.fit(
            [input("device-offset-ref-seed11.jsonl"), input("device-offset-m8-seed11.jsonl")], reference: "sim-ref"
        )
        XCTAssertEqual(fit.table.origin, .simulated)
        let entry = try XCTUnwrap(fit.table.entries.first { $0.receiver == "sim-m8" && $0.source == .rssi })
        // Provisional bound of the task (1.5 dB); the value of this pair is exact because both files share the noise.
        XCTAssertEqual(entry.offsetDb, -8.0, accuracy: 1.5)
        XCTAssertEqual(entry.offsetDb, -8.0, accuracy: 0.01, "recorded actual value of this fixture: -8.00 dB")
        XCTAssertGreaterThanOrEqual(entry.beacons, 3)
        XCTAssertGreaterThanOrEqual(entry.cells, 8)
        XCTAssertTrue(fit.rejections.isEmpty)
    }

    func testCommittedTableDecodesAndMatchesAFreshFit() throws {
        let data = try Data(contentsOf: directory.appendingPathComponent("expected-table.json"))
        let table = try DeviceRSSIOffsetTable.decode(data)
        XCTAssertEqual(table.origin, .simulated)
        XCTAssertNil(DeviceRSSIOffsetTable.acceptedForApp(table), "a simulated table is never accepted by the app")
        let fit = try DeviceRSSIOffsetEstimator.fit(
            [input("device-offset-ref-seed11.jsonl"), input("device-offset-m8-seed11.jsonl")], reference: "sim-ref"
        )
        XCTAssertEqual(try fit.table.encoded(), data)
    }

    func testNoCommittedTableOrRecordingHasOriginMeasured() throws {
        let tables = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
        XCTAssertFalse(tables.isEmpty)
        for url in tables {
            let table = try DeviceRSSIOffsetTable.decode(Data(contentsOf: url))
            XCTAssertNotEqual(table.origin, .measured, url.lastPathComponent)
        }
        let recordings = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jsonl" }
        XCTAssertGreaterThanOrEqual(recordings.count, 2)
        for url in recordings {
            let lines = try NavigationRecordLine.parse(jsonl: String(contentsOf: url, encoding: .utf8))
            let origin = DeviceOffsetInput(name: url.lastPathComponent, lines: lines).origin
            XCTAssertEqual(origin, .simulated, url.lastPathComponent)
            XCTAssertLessThanOrEqual(try Data(contentsOf: url).count, 60_000, url.lastPathComponent)
        }
    }

    func testReadmeStatesOriginAndGeneratorCommand() throws {
        let readme = try String(contentsOf: directory.appendingPathComponent("README.md"), encoding: .utf8)
        XCTAssertTrue(readme.contains("simulated"))
        XCTAssertTrue(readme.contains("simlab generate"))
        XCTAssertTrue(readme.contains("not a calibration of any real phone"))
    }
}
