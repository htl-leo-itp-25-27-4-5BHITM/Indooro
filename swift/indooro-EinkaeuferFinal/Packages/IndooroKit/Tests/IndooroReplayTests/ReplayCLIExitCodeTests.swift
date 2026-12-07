import Foundation
import XCTest

/// Runs the real `indooro-replay` executable (scenarios "Wrong call", "Missing truth", "One strategy on Linux" of
/// positioning-strategy). The executable is a product of the package and is built next to the test bundle by
/// `swift build --build-tests` / `swift test`; if it is not there the tests are skipped, never passed.
/// Synthetic fixture, NOT a measurement.
final class ReplayCLIExitCodeTests: XCTestCase {
    private func executable() throws -> URL {
        let starts = [
            URL(fileURLWithPath: ProcessInfo.processInfo.arguments[0]),
            Bundle(for: Self.self).bundleURL,
            Bundle.main.bundleURL,
        ]
        for start in starts {
            var directory = start
            for _ in 0..<4 {
                directory = directory.deletingLastPathComponent()
                let candidate = directory.appendingPathComponent("indooro-replay")
                if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
            }
        }
        throw XCTSkip("indooro-replay is not built next to the test bundle (run `swift build --product indooro-replay`)")
    }

    private struct Outcome { let status: Int32; let output: String; let error: String }

    private func run(_ arguments: [String]) throws -> Outcome {
        let process = Process()
        process.executableURL = try executable()
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Outcome(status: process.terminationStatus,
                       output: String(decoding: outData, as: UTF8.self),
                       error: String(decoding: errData, as: UTF8.self))
    }

    private var recording: String { ReplayFixtures.directory.appendingPathComponent(ReplayFixtures.recordingName).path }
    private var layout: String { ReplayFixtures.directory.appendingPathComponent("layout-synthetic-testraum.json").path }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("indooro-replay-cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testWithoutLayoutTheUsageIsPrintedAndTheExitCodeIs2() throws {
        let outcome = try run([recording])
        XCTAssertEqual(outcome.status, 2)
        XCTAssertTrue(outcome.error.contains("No --layout given"))
        XCTAssertTrue(outcome.error.contains("Usage: indooro-replay"))
    }

    func testUnknownStrategyExitsWith2AndNamesTheKnownIDs() throws {
        let outcome = try run([recording, "--layout", layout, "--strategies", "trilateration,kalman2"])
        XCTAssertEqual(outcome.status, 2)
        XCTAssertTrue(outcome.error.contains("Unknown strategy kalman2"))
        XCTAssertTrue(outcome.error.contains("trilateration"))
    }

    func testOneStrategyWritesTheFourFileKindsAndExitsWith0() throws {
        let directory = try temporaryDirectory()
        let outcome = try run([recording, "--layout", layout, "--strategies", "trilateration", "--out", directory.path])
        XCTAssertEqual(outcome.status, 0, outcome.error)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        let name = (ReplayFixtures.recordingName as NSString).deletingPathExtension
        XCTAssertEqual(files, [
            "\(name)-comparison.csv", "\(name)-comparison.json", "\(name)-comparison.txt", "\(name)-trilateration-ticks.csv",
        ])
    }

    func testRecordingWithoutTruthWritesFilesAndExitsWith3() throws {
        let directory = try temporaryDirectory()
        let withoutTruth = try ReplayFixtures.recordingText()
            .split(whereSeparator: \.isNewline)
            .filter { !$0.contains("\"type\":\"truth\"") }
            .joined(separator: "\n") + "\n"
        let file = directory.appendingPathComponent("no-truth.jsonl")
        try withoutTruth.write(to: file, atomically: true, encoding: .utf8)
        let out = directory.appendingPathComponent("out")
        let outcome = try run([file.path, "--layout", layout, "--out", out.path])
        XCTAssertEqual(outcome.status, 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: out.appendingPathComponent("no-truth-comparison.json").path))
        XCTAssertFalse(outcome.output.contains("Median (m)"))
    }

    func testVersionPrintsOneStampLineAndExitsWith0() throws {
        let outcome = try run(["--version"])
        XCTAssertEqual(outcome.status, 0, outcome.error)
        let lines = outcome.output.split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(lines.count, 1, outcome.output)
        let pattern = "^indooro-replay build tree=([0-9a-f]{40}|unstamped) commit=([0-9a-f]{40}|unknown) dirty=(true|false|unknown) swift=[^ ]+ platform=(linux|macos)$"
        XCTAssertNotNil(String(lines.first ?? "").range(of: pattern, options: .regularExpression), outcome.output)
    }

    func testVersionIgnoresEveryOtherArgument() throws {
        let outcome = try run(["--version", "no-such-recording.jsonl", "--layout", "no-such-layout.json", "--strategies", "unknownStrategy"])
        XCTAssertEqual(outcome.status, 0, outcome.error)
        XCTAssertTrue(outcome.output.hasPrefix("indooro-replay build tree="))
    }

    func testWithoutArgumentsTheUsageIsStillPrintedWithExitCode2AndMentionsVersion() throws {
        let outcome = try run([])
        XCTAssertEqual(outcome.status, 2)
        XCTAssertTrue(outcome.output.contains("Usage: indooro-replay"))
        XCTAssertTrue(outcome.output.contains("--version"))
    }

    func testHelpStillExitsWith0() throws {
        XCTAssertEqual(try run(["--help"]).status, 0)
    }
}
