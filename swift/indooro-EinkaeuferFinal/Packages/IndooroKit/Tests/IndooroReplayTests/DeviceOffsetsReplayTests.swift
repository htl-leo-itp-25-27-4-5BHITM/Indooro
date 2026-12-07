import Foundation
import IndooroModels
import IndooroNavigation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroReplay

/// Requirements "No behaviour change without a table" and "Replay option" of device-rssi-calibration, library
/// part. The recording is generated (`simulated`), the offsets are test values; nothing here is a measurement.
final class DeviceOffsetsReplayTests: XCTestCase {
    private let receiver = "iPhone99,1"

    private func layout() throws -> LayoutData { try TestLayouts.demoSupermarket(beaconSpacing: 8) }

    private func layoutJSON() throws -> Data { try JSONEncoder().encode(layout()) }

    /// RSSI-only walk with a session line (`simulated`, receiver `iPhone99,1`).
    private func recording(shift: Int = 0, receiver: String? = "iPhone99,1", origin: RecordingOrigin = .simulated) throws -> String {
        var generator = SyntheticRecording(layout: try layout(), seed: 4242)
        generator.source = .rssi
        generator.walk([SIMD2(2.5, 9.5), SIMD2(22.5, 9.5)], speed: 1.2)
        var lines: [NavigationRecordLine] = [.session(SessionRecord(
            t: 0, schema: "indooro-recording/3", origin: origin, receiver: receiver
        ))]
        lines += generator.lines.map { line in
            guard shift != 0, case .measurement(var record) = line else { return line }
            record.rssi += shift
            return .measurement(record)
        }
        return try NavigationRecordLine.jsonl(lines)
    }

    private func table(offset: Double, source: MeasurementSourceKind = .rssi, receiver: String = "iPhone99,1") -> DeviceRSSIOffsetTable {
        DeviceRSSIOffsetTable(origin: .simulated, reference: "REF", entries: [
            DeviceRSSIOffsetEntry(receiver: receiver, source: source, offsetDb: offset, sigmaDb: 0, standardErrorDb: 0, pairs: 0, beacons: 0, cells: 0),
        ])
    }

    private func run(_ text: String, table: DeviceRSSIOffsetTable? = nil, name: String = "gen.jsonl") throws -> ReplayComparisonResult {
        try ReplayComparison.run(
            recordingJSONL: text, layoutJSON: layoutJSON(), recordingName: name,
            options: ReplayComparisonOptions(deviceOffsets: table)
        )
    }

    private func csv(_ result: ReplayComparisonResult) -> String { result.tickCSV(.trilateration) }

    func testReversibleShiftGivesIdenticalTicks() throws {
        let original = try run(recording())
        let shiftedWithTable = try run(recording(shift: -8), table: table(offset: -8))
        let shiftedWithoutTable = try run(recording(shift: -8))
        XCTAssertGreaterThan(original.epochCount, 20)
        XCTAssertEqual(csv(original), csv(shiftedWithTable))
        XCTAssertEqual(original.csv(), shiftedWithTable.csv())
        XCTAssertNotEqual(csv(original), csv(shiftedWithoutTable), "the shift must be visible without the table")
    }

    func testReceiverWithoutEntryChangesNothing() throws {
        let plain = try run(recording())
        let other = try run(recording(), table: table(offset: -8, receiver: "iPhone1,1"))
        XCTAssertEqual(plain.csv(), other.csv())
        let report = try XCTUnwrap(other.deviceOffsets)
        XCTAssertFalse(report.applied)
        XCTAssertEqual(report.receiver, receiver)
    }

    func testEmptyTableAndZeroOffsetChangeNothing() throws {
        let plain = try run(recording())
        XCTAssertEqual(plain.csv(), try run(recording(), table: DeviceRSSIOffsetTable(origin: .simulated, reference: "REF", entries: [])).csv())
        XCTAssertEqual(plain.csv(), try run(recording(), table: table(offset: 0)).csv())
    }

    func testRecordingWithoutReceiverAppliesNothing() throws {
        let text = try recording(receiver: nil)
        let result = try run(text, table: table(offset: -8))
        let report = try XCTUnwrap(result.deviceOffsets)
        XCTAssertFalse(report.applied)
        XCTAssertNil(report.receiver)
        XCTAssertEqual(result.csv(), try run(text).csv())
    }

    func testDeviceModelIsTheFallbackReceiver() throws {
        var lines = try NavigationRecordLine.parse(jsonl: recording(receiver: nil))
        if case .session(var session) = lines[0] {
            session.deviceModel = receiver
            lines[0] = .session(session)
        }
        let result = try run(NavigationRecordLine.jsonl(lines), table: table(offset: -8))
        XCTAssertTrue(try XCTUnwrap(result.deviceOffsets).applied)
    }

    // MARK: Output states

    func testOutputStatesReferenceOriginAndOffset() throws {
        let result = try run(recording(shift: -8), table: table(offset: -8))
        let report = try XCTUnwrap(result.deviceOffsets)
        XCTAssertEqual(report.reference, "REF")
        XCTAssertEqual(report.tableOrigin, .simulated)
        XCTAssertTrue(report.applied)
        XCTAssertEqual(report.offsetDb[.rssi], -8)

        let text = result.summaryText()
        XCTAssertTrue(text.contains("Geraeteoffsets: Tabelle angewendet"), text)
        XCTAssertTrue(text.contains("Referenz REF"), text)
        XCTAssertTrue(text.contains("origin simulated"), text)
        XCTAssertTrue(text.contains("rssi -8.00 dB"), text)

        let json = try JSONSerialization.jsonObject(with: result.json()) as? [String: Any]
        let object = try XCTUnwrap(json?["deviceOffsets"] as? [String: Any])
        XCTAssertEqual(object["reference"] as? String, "REF")
        XCTAssertEqual(object["origin"] as? String, "simulated")
        XCTAssertEqual(object["applied"] as? Bool, true)
        XCTAssertEqual((object["offsetDb"] as? [String: Any])?["rssi"] as? Double, -8)
    }

    func testOutputWithoutTableSaysSo() throws {
        let result = try run(recording())
        XCTAssertNil(result.deviceOffsets)
        XCTAssertTrue(result.summaryText().contains("Geraeteoffsets: keine Tabelle verwendet"))
        let json = try JSONSerialization.jsonObject(with: result.json()) as? [String: Any]
        XCTAssertNil(json?["deviceOffsets"], "without a table the JSON is unchanged")
    }

    func testOutputWithoutMatchingEntrySaysNoneApplied() throws {
        let result = try run(recording(), table: table(offset: -8, receiver: "iPhone1,1"))
        let text = result.summaryText()
        XCTAssertTrue(text.contains("Geraeteoffsets: Tabelle geladen, kein Offset angewendet"), text)
        let json = try JSONSerialization.jsonObject(with: result.json()) as? [String: Any]
        XCTAssertEqual((json?["deviceOffsets"] as? [String: Any])?["applied"] as? Bool, false)
    }

    func testNonMeasuredTableAddsAWarning() throws {
        let result = try run(recording(), table: table(offset: -8))
        XCTAssertTrue(result.warnings.contains { $0.contains("Geraeteoffsets") && $0.contains("simulated") }, "\(result.warnings)")
    }
}

/// The real `indooro-replay` executable with `--device-offsets` (skipped, never passed, when it is not built).
final class ReplayDeviceOffsetsCLITests: XCTestCase {
    private func executable(_ name: String) throws -> URL {
        let starts = [
            URL(fileURLWithPath: ProcessInfo.processInfo.arguments[0]),
            Bundle(for: Self.self).bundleURL,
            Bundle.main.bundleURL,
        ]
        for start in starts {
            var directory = start
            for _ in 0..<4 {
                directory = directory.deletingLastPathComponent()
                let candidate = directory.appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
            }
        }
        throw XCTSkip("\(name) is not built next to the test bundle (run `swift build --product \(name)`)")
    }

    private func run(_ arguments: [String]) throws -> (status: Int32, out: String, err: String) {
        let process = Process()
        process.executableURL = try executable("indooro-replay")
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: outData, as: UTF8.self), String(decoding: errData, as: UTF8.self))
    }

    func testReplayShowsTheCorrectionAndTheAbsenceOfOne() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("indooro-offsets-replay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }

        var generator = SyntheticRecording(layout: try TestLayouts.demoSupermarket(beaconSpacing: 8), seed: 4242)
        generator.source = .rssi
        generator.walk([SIMD2(2.5, 9.5), SIMD2(12.5, 9.5)], speed: 1.2)
        let session = NavigationRecordLine.session(SessionRecord(t: 0, schema: "indooro-recording/3", origin: .simulated, receiver: "iPhone99,1"))
        try NavigationRecordLine.jsonl([session] + generator.lines).write(to: directory.appendingPathComponent("gen.jsonl"), atomically: true, encoding: .utf8)
        try JSONEncoder().encode(TestLayouts.demoSupermarket(beaconSpacing: 8)).write(to: directory.appendingPathComponent("layout.json"))
        let table = DeviceRSSIOffsetTable(origin: .simulated, reference: "REF", entries: [
            DeviceRSSIOffsetEntry(receiver: "iPhone99,1", source: .rssi, offsetDb: -8, sigmaDb: 0, standardErrorDb: 0, pairs: 0, beacons: 0, cells: 0),
        ])
        try table.encoded().write(to: directory.appendingPathComponent("table.json"))
        let recording = directory.appendingPathComponent("gen.jsonl").path
        let layout = directory.appendingPathComponent("layout.json").path

        let with = try run([recording, "--layout", layout, "--device-offsets", directory.appendingPathComponent("table.json").path])
        XCTAssertEqual(with.status, 0, with.err)
        XCTAssertTrue(with.out.contains("Geraeteoffsets: Tabelle angewendet"), with.out)
        XCTAssertTrue(with.out.contains("rssi -8.00 dB"), with.out)

        let without = try run([recording, "--layout", layout])
        XCTAssertEqual(without.status, 0, without.err)
        XCTAssertTrue(without.out.contains("Geraeteoffsets: keine Tabelle verwendet"), without.out)

        try Data("{}".utf8).write(to: directory.appendingPathComponent("bad.json"))
        let bad = try run([recording, "--layout", layout, "--device-offsets", directory.appendingPathComponent("bad.json").path])
        XCTAssertEqual(bad.status, 2)
        XCTAssertTrue(bad.err.contains("--device-offsets"), bad.err)
        let missing = try run([recording, "--layout", layout, "--device-offsets", directory.appendingPathComponent("nope.json").path])
        XCTAssertEqual(missing.status, 2)
    }
}
