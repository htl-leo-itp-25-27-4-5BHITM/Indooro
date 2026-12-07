import Foundation
import IndooroNavigation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroReplay

/// `indooro-device-offsets` (`fit`, `check`, `rebase`) through `DeviceOffsetsCommand.run(arguments:)`. All
/// recordings are generated in a temporary directory with origin `simulated`; nothing here is a measurement.
final class DeviceOffsetsCommandTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("indooro-device-offsets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func path(_ name: String) -> String { directory.appendingPathComponent(name).path }

    /// 10 cells x 4 beacons, 5 readings per key, 10 s truth hold per cell; every value shifted by `shift` dB.
    @discardableResult
    private func writeRecording(
        _ name: String, receiver: String?, shift: Int, origin: RecordingOrigin? = .simulated,
        schema: String = "indooro-recording/3", source: MeasurementSourceKind = .ranging
    ) throws -> String {
        var lines: [NavigationRecordLine] = [.session(SessionRecord(t: 0, schema: schema, origin: origin, receiver: receiver))]
        for cell in 0..<10 {
            let start = 100.0 + Double(cell) * 30
            lines.append(.truth(TruthRecord(t: start, x: Float(cell) + 0.5, y: 0.5)))
            for sample in 0..<5 {
                for beacon in 1...4 {
                    lines.append(.measurement(MeasurementRecord(
                        t: start + 1 + Double(sample), source: source, beacon: "B\(beacon)",
                        rssi: -60 - 3 * cell - beacon + shift
                    )))
                }
            }
            lines.append(.truth(TruthRecord(t: start + 10, x: Float(cell) + 0.5, y: 0.5)))
        }
        try NavigationRecordLine.jsonl(lines).write(to: URL(fileURLWithPath: path(name)), atomically: true, encoding: .utf8)
        return path(name)
    }

    private func run(_ arguments: [String]) -> (exitCode: Int32, stdout: String) {
        DeviceOffsetsCommand.run(arguments: arguments)
    }

    // MARK: fit

    func testFitWritesATableAndCheckAcceptsIt() throws {
        let a = try writeRecording("ref.jsonl", receiver: "REF", shift: 0)
        let b = try writeRecording("p.jsonl", receiver: "iPhone99,1", shift: -8)
        let out = path("table.json")
        let result = run(["fit", "--reference", "REF", "--out", out, a, b])
        XCTAssertEqual(result.exitCode, 0, result.stdout)
        XCTAssertTrue(result.stdout.contains("iPhone99,1"), result.stdout)
        XCTAssertTrue(result.stdout.contains("offset -8.00"), result.stdout)
        XCTAssertTrue(result.stdout.contains("pairs 40"), result.stdout)
        XCTAssertTrue(result.stdout.contains("beacons 4"), result.stdout)
        XCTAssertTrue(result.stdout.contains("cells 10"), result.stdout)
        XCTAssertTrue(result.stdout.contains("origin simulated"), result.stdout)
        XCTAssertTrue(result.stdout.contains("not a measurement"), result.stdout)
        let table = try DeviceRSSIOffsetTable.decode(Data(contentsOf: URL(fileURLWithPath: out)))
        XCTAssertEqual(table.origin, .simulated)
        let offset = try XCTUnwrap(table.offset(receiver: "iPhone99,1", source: .ranging))
        XCTAssertEqual(offset, -8.0, accuracy: 0.01)

        let check = run(["check", out])
        XCTAssertEqual(check.exitCode, 0, check.stdout)
        XCTAssertTrue(check.stdout.contains("origin simulated"), check.stdout)
        XCTAssertTrue(check.stdout.contains("reference REF"), check.stdout)
    }

    func testFitOutputIsByteIdenticalOnASecondRun() throws {
        let a = try writeRecording("ref.jsonl", receiver: "REF", shift: 0)
        let b = try writeRecording("p.jsonl", receiver: "iPhone99,1", shift: -8)
        let first = run(["fit", "--reference", "REF", "--out", path("one.json"), "--notes", "generated test data", a, b])
        let second = run(["fit", "--reference", "REF", "--out", path("two.json"), "--notes", "generated test data", b, a])
        XCTAssertEqual(first.exitCode, 0)
        XCTAssertEqual(second.exitCode, 0)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path("one.json"))), try Data(contentsOf: URL(fileURLWithPath: path("two.json"))))
        XCTAssertEqual(first.stdout.replacingOccurrences(of: "one.json", with: "X"), second.stdout.replacingOccurrences(of: "two.json", with: "X"))
        let table = try DeviceRSSIOffsetTable.decode(Data(contentsOf: URL(fileURLWithPath: path("one.json"))))
        XCTAssertEqual(table.notes, "generated test data")
    }

    func testLegacyRecordingExitsWithTwoAndNamesUnknownOrigin() throws {
        let legacy = try writeRecording("legacy.jsonl", receiver: "REF", shift: 0, origin: nil, schema: "indooro-recording/2")
        let b = try writeRecording("p.jsonl", receiver: "P", shift: -8)
        let result = run(["fit", "--reference", "REF", "--out", path("t.json"), legacy, b])
        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.stdout.contains("unknownOrigin"), result.stdout)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path("t.json")))
    }

    func testMixedOriginsExitWithTwo() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0, origin: .simulated)
        let b = try writeRecording("b.jsonl", receiver: "P", shift: -8, origin: .external)
        let result = run(["fit", "--reference", "REF", "--out", path("t.json"), a, b])
        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.stdout.contains("mixedOrigins"), result.stdout)
    }

    func testMissingSessionMissingFileAndBrokenFileExitWithTwo() throws {
        let b = try writeRecording("p.jsonl", receiver: "P", shift: -8)
        try "{\"type\":\"truth\",\"t\":1,\"x\":1,\"y\":1}\n".write(toFile: path("nosession.jsonl"), atomically: true, encoding: .utf8)
        let noSession = run(["fit", "--reference", "REF", "--out", path("t.json"), path("nosession.jsonl"), b])
        XCTAssertEqual(noSession.exitCode, 2)
        XCTAssertTrue(noSession.stdout.contains("noSession"), noSession.stdout)

        let missing = run(["fit", "--reference", "REF", "--out", path("t.json"), path("does-not-exist.jsonl"), b])
        XCTAssertEqual(missing.exitCode, 2)

        try "this is not json\n".write(toFile: path("broken.jsonl"), atomically: true, encoding: .utf8)
        let broken = run(["fit", "--reference", "REF", "--out", path("t.json"), path("broken.jsonl"), b])
        XCTAssertEqual(broken.exitCode, 2)

        let noReference = run(["fit", "--reference", "NOPE", "--out", path("t.json"), b])
        XCTAssertEqual(noReference.exitCode, 2)
        XCTAssertTrue(noReference.stdout.contains("referenceMissing"), noReference.stdout)
    }

    func testBadArgumentsExitWithTwo() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0)
        XCTAssertEqual(run([]).exitCode, 2)
        XCTAssertEqual(run(["unknown"]).exitCode, 2)
        XCTAssertEqual(run(["fit", "--out", path("t.json"), a]).exitCode, 2)                    // no reference
        XCTAssertEqual(run(["fit", "--reference", "REF", a]).exitCode, 2)                       // no out
        XCTAssertEqual(run(["fit", "--reference", "REF", "--out", path("t.json")]).exitCode, 2) // no recording
        XCTAssertEqual(run(["fit", "--reference", "REF", "--out", path("t.json"), "--bogus", a]).exitCode, 2)
        XCTAssertEqual(run(["fit", "--reference", "bad name", "--out", path("t.json"), a]).exitCode, 2)
        XCTAssertEqual(run(["check"]).exitCode, 2)
        XCTAssertEqual(run(["rebase", "--to", "X"]).exitCode, 2)
        XCTAssertEqual(run(["--help"]).exitCode, 0)
    }

    func testNoEntryExitsWithThree() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0, source: .ranging)
        let b = try writeRecording("b.jsonl", receiver: "P", shift: -8, source: .rssi)
        let result = run(["fit", "--reference", "REF", "--out", path("t.json"), a, b])
        XCTAssertEqual(result.exitCode, 3, result.stdout)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path("t.json")))
    }

    func testRejectionsAreReportedWithReceiverAndReason() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0)
        let b = try writeRecording("b.jsonl", receiver: "P", shift: 35)   // implausible (+35 dB)
        let result = run(["fit", "--reference", "REF", "--out", path("t.json"), a, b])
        XCTAssertEqual(result.exitCode, 3)
        XCTAssertTrue(result.stdout.contains("rejected P ranging: implausible"), result.stdout)
        XCTAssertTrue(result.stdout.contains("skipped"), result.stdout)
    }

    // MARK: check and rebase

    func testCheckRejectsInvalidFiles() throws {
        try "{}".write(toFile: path("bad.json"), atomically: true, encoding: .utf8)
        let bad = run(["check", path("bad.json")])
        XCTAssertEqual(bad.exitCode, 2)
        XCTAssertTrue(bad.stdout.contains("schema") || bad.stdout.contains("origin"), bad.stdout)
        XCTAssertEqual(run(["check", path("missing.json")]).exitCode, 2)
    }

    func testRebaseMovesTheReference() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0)
        let b = try writeRecording("b.jsonl", receiver: "P", shift: -8)
        XCTAssertEqual(run(["fit", "--reference", "REF", "--out", path("t.json"), a, b]).exitCode, 0)
        let result = run(["rebase", "--to", "P", "--out", path("rebased.json"), path("t.json")])
        XCTAssertEqual(result.exitCode, 0, result.stdout)
        let table = try DeviceRSSIOffsetTable.decode(Data(contentsOf: URL(fileURLWithPath: path("rebased.json"))))
        XCTAssertEqual(table.reference, "P")
        XCTAssertEqual(try XCTUnwrap(table.offset(receiver: "REF", source: .ranging)), 8.0, accuracy: 0.01)
        XCTAssertEqual(table.offset(receiver: "P", source: .ranging), 0)
        XCTAssertEqual(table.origin, .simulated)

        let again = run(["rebase", "--to", "P", "--out", path("rebased2.json"), path("t.json")])
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path("rebased.json"))), try Data(contentsOf: URL(fileURLWithPath: path("rebased2.json"))))
        XCTAssertEqual(again.exitCode, 0)
    }

    func testRebaseToReceiverWithoutEntryExitsWithTwo() throws {
        let a = try writeRecording("a.jsonl", receiver: "REF", shift: 0)
        let b = try writeRecording("b.jsonl", receiver: "P", shift: -8)
        XCTAssertEqual(run(["fit", "--reference", "REF", "--out", path("t.json"), a, b]).exitCode, 0)
        let result = run(["rebase", "--to", "UNKNOWN", "--out", path("r.json"), path("t.json")])
        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.stdout.contains("noEntryForReference"), result.stdout)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path("r.json")))
    }
}
