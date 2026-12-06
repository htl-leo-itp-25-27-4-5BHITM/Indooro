import XCTest
@testable import IndooroNavigation

/// Reads the shared conformance samples of `recording/schema/samples` (design D10) and checks the Swift decoder
/// against `expectations.json`. The Python runner owns pattern validation; Swift checks structure and behaviour.
final class RecordingConformanceTests: XCTestCase {
    private static var samplesRoot: URL? {
        var url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<12 {
            let candidate = url.appendingPathComponent("recording/schema/samples")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            url.deleteLastPathComponent()
        }
        return nil
    }

    private func samples() throws -> (root: URL, expectations: [String: [String: Any]]) {
        let root = try XCTUnwrap(Self.samplesRoot, "recording/schema/samples not found above \(#filePath)")
        let data = try Data(contentsOf: root.appendingPathComponent("expectations.json"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: [String: Any]])
        return (root, object)
    }

    private func lineType(_ line: NavigationRecordLine) -> String {
        switch line {
        case .measurement: return "measurement"
        case .layout: return "layout"
        case .event: return "event"
        case .truth: return "truth"
        case .step: return "step"
        case .heading: return "heading"
        case .scan: return "scan"
        case .session: return "session"
        case .sync: return "sync"
        }
    }

    /// Line types the Swift reader does not model: it skips them (like any unknown type). `shadow` lines carry
    /// no measurement and are ignored by the replay.
    private static let skippedTypes: Set<String> = ["shadow"]

    func testEverySampleFileHasAnExpectationAndViceVersa() throws {
        let (root, expectations) = try samples()
        var files: Set<String> = []
        for folder in ["valid", "invalid"] {
            let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)
            for name in names where name.hasSuffix(".jsonl") {
                files.insert("\(folder)/\(name.dropLast(".jsonl".count))")
            }
        }
        XCTAssertEqual(files, Set(expectations.keys))
    }

    func testValidSamplesParseAndMatchTheSummary() throws {
        let (root, expectations) = try samples()
        var checked = 0
        for (key, expectation) in expectations.sorted(by: { $0.key < $1.key }) where key.hasPrefix("valid/") {
            checked += 1
            let text = try String(contentsOf: root.appendingPathComponent(key + ".jsonl"), encoding: .utf8)
            let lines = try NavigationRecordLine.parse(jsonl: text)
            let summary = try XCTUnwrap(expectation["summary"] as? [String: Any], key)

            let session: SessionRecord? = lines.compactMap { if case .session(let record) = $0 { return record } else { return nil } }.first
            XCTAssertEqual(session?.schema, summary["schema"] as? String, "\(key) schema")
            let origin = RecordingOrigin.resolve(session: session, fileName: key)
            XCTAssertEqual(origin.rawValue, summary["origin"] as? String, "\(key) origin")

            var counts: [String: Int] = [:]
            for line in lines { counts[lineType(line), default: 0] += 1 }
            var expectedCounts = try XCTUnwrap(summary["lines"] as? [String: Int], key)
            for skipped in Self.skippedTypes { expectedCounts[skipped] = nil }
            XCTAssertEqual(counts, expectedCounts, "\(key) line counts")

            let truths: [TruthRecord] = lines.compactMap { if case .truth(let record) = $0 { return record } else { return nil } }
            // The shared summary counts every truth line that is not `kind: continuous` as a marker point.
            XCTAssertEqual(truths.filter { $0.kind != .continuous }.count, summary["markers"] as? Int, "\(key) markers")
            XCTAssertEqual(truths.filter { $0.kind == .continuous }.count, summary["continuousTruth"] as? Int, "\(key) continuous truth")

            let readers = try XCTUnwrap(expectation["readers"] as? [String: Any], key)
            XCTAssertEqual(readers["swift"] as? String, "accepts", key)
        }
        XCTAssertGreaterThanOrEqual(checked, 10)
    }

    func testInvalidSamplesFollowTheSwiftReaderExpectation() throws {
        let (root, expectations) = try samples()
        var checked = 0
        for (key, expectation) in expectations.sorted(by: { $0.key < $1.key }) where key.hasPrefix("invalid/") {
            checked += 1
            let text = try String(contentsOf: root.appendingPathComponent(key + ".jsonl"), encoding: .utf8)
            let readers = try XCTUnwrap(expectation["readers"] as? [String: Any], key)
            let swift = try XCTUnwrap(readers["swift"] as? String, key)
            switch swift {
            case "throws": XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: text), key)
            case "accepts": XCTAssertNoThrow(try NavigationRecordLine.parse(jsonl: text), key)
            default: XCTFail("\(key): unexpected readers.swift value \(swift)")
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 12)
    }
}
