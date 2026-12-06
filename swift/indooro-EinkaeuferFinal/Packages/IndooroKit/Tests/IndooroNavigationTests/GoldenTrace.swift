import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Golden traces (design D9 of `add-positioning-strategy-interface`): one JSON line per replay tick with every
/// floating point value stored as its IEEE bit pattern, a header line and a final metrics line.
///
/// Rules (see `TESTING.md`, "Golden traces"):
/// - Files live in `NavigationFixtures/golden/<name>.golden.jsonl`.
/// - The header names the platform that recorded the file (`apple` or `linux`). The comparison is exact on that
///   platform and uses the tolerance classes of `ReplayTolerance` on any other platform.
/// - `UPDATE_GOLDEN=1` rewrites the files. Never re-record without a change note; a diff after a refactor
///   means the refactor changed behaviour.
enum GoldenTrace {
    struct Header: Codable, Equatable {
        var golden: Int
        var name: String
        var platform: String
    }

    struct Tick: Codable, Equatable {
        var t: UInt64
        var truth: [UInt32]?
        var solved: [UInt32]?
        var projected: [UInt32]?
        var confidence: UInt32
        var beaconsUsed: Int
        var routeRebuild: Bool
        var stopChange: Bool
    }

    struct Metrics: Codable, Equatable {
        var tickCount: Int
        var durationSeconds: UInt64
        var rerouteCount: Int
        var reroutesPerMinute: UInt64
        var activeStopChangesWithoutEvent: Int
        var projectedJumps: Int
        var maxProjectedStepMeters: UInt64
        var meanLagMeters: UInt64?
        var p95LagMeters: UInt64?
        var offRouteDetectionDelays: [UInt64]
        var lowConfidenceToggles: Int
        var routeBuildCount: Int
    }

    struct Trace: Equatable {
        var header: Header
        var ticks: [Tick]
        var metrics: Metrics
    }

    static var currentPlatform: String {
        #if canImport(Darwin)
        return "apple"
        #else
        return "linux"
        #endif
    }

    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // IndooroNavigationTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // IndooroKit
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // indooro-EinkaeuferFinal
            .appendingPathComponent("NavigationFixtures/golden", isDirectory: true)
    }

    private static func bits(_ point: SIMD2<Float>?) -> [UInt32]? {
        point.map { [$0.x.bitPattern, $0.y.bitPattern] }
    }

    private static func point(_ bits: [UInt32]?) -> SIMD2<Float>? {
        bits.map { SIMD2(Float(bitPattern: $0[0]), Float(bitPattern: $0[1])) }
    }

    /// Runs the replay and returns the trace in memory.
    static func capture(
        name: String,
        recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        entrance: SIMD2<Float>? = nil
    ) -> Trace {
        var ticks: [Tick] = []
        let metrics = NavigationReplay.run(recording: recording, layout: layout, config: config, entrance: entrance) { tick in
            ticks.append(Tick(
                t: tick.t.bitPattern,
                truth: bits(tick.truth),
                solved: bits(tick.solved),
                projected: bits(tick.projected),
                confidence: tick.confidence.bitPattern,
                beaconsUsed: tick.beaconsUsed,
                routeRebuild: tick.routeRebuild,
                stopChange: tick.stopChange
            ))
        }
        return Trace(
            header: Header(golden: 1, name: name, platform: currentPlatform),
            ticks: ticks,
            metrics: Metrics(
                tickCount: metrics.tickCount,
                durationSeconds: metrics.durationSeconds.bitPattern,
                rerouteCount: metrics.rerouteCount,
                reroutesPerMinute: metrics.reroutesPerMinute.bitPattern,
                activeStopChangesWithoutEvent: metrics.activeStopChangesWithoutEvent,
                projectedJumps: metrics.projectedJumps,
                maxProjectedStepMeters: metrics.maxProjectedStepMeters.bitPattern,
                meanLagMeters: metrics.meanLagMeters?.bitPattern,
                p95LagMeters: metrics.p95LagMeters?.bitPattern,
                offRouteDetectionDelays: metrics.offRouteDetectionDelays.map(\.bitPattern),
                lowConfidenceToggles: metrics.lowConfidenceToggles,
                routeBuildCount: metrics.routeBuildCount
            )
        )
    }

    /// One JSON line per tick (`record(...)` of the task description): header, ticks, metrics.
    static func record(
        name: String,
        recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        entrance: SIMD2<Float>? = nil
    ) throws -> [String] {
        try lines(of: capture(name: name, recording: recording, layout: layout, config: config, entrance: entrance))
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static func lines(of trace: Trace) throws -> [String] {
        func line<T: Encodable>(_ value: T) throws -> String {
            String(decoding: try encoder.encode(value), as: UTF8.self)
        }
        return try [line(trace.header)] + trace.ticks.map { try line($0) } + [line(trace.metrics)]
    }

    static func parse(_ lines: [String]) throws -> Trace {
        let decoder = JSONDecoder()
        guard lines.count >= 2 else { throw GoldenError.malformed("fewer than two lines") }
        func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
            try decoder.decode(type, from: Data(text.utf8))
        }
        return Trace(
            header: try decode(Header.self, lines[0]),
            ticks: try lines[1..<(lines.count - 1)].map { try decode(Tick.self, $0) },
            metrics: try decode(Metrics.self, lines[lines.count - 1])
        )
    }

    enum GoldenError: Error { case malformed(String) }

    static func fileURL(_ name: String) -> URL {
        directory.appendingPathComponent("\(name).golden.jsonl")
    }

    static var updateRequested: Bool {
        ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1"
    }

    /// Differences between `actual` and the golden `expected`; empty when equal (exact on the recording platform,
    /// within tolerance classes elsewhere). The first entry names the first differing tick index and field.
    static func differences(actual: Trace, expected: Trace, exact: Bool) -> [String] {
        var result: [String] = []
        func note(_ message: String) {
            if result.count < 20 { result.append(message) }
        }
        if actual.ticks.count != expected.ticks.count {
            note("tick count \(actual.ticks.count) != golden \(expected.ticks.count)")
        }
        func comparePoint(_ index: Int, _ field: String, _ a: [UInt32]?, _ e: [UInt32]?) {
            if exact {
                if a != e { note("tick \(index) \(field): \(String(describing: a)) != golden \(String(describing: e)) (bit patterns)") }
                return
            }
            switch (point(a), point(e)) {
            case (nil, nil): break
            case let (pa?, pe?):
                for (axis, x, y) in [("x", pa.x, pe.x), ("y", pa.y, pe.y)] where !(abs(x - y) <= Float(ReplayTolerance.position)) {
                    note("tick \(index) \(field).\(axis) [position]: \(x) vs golden \(y), tolerance \(ReplayTolerance.position)")
                }
            default:
                note("tick \(index) \(field): presence differs (\(a == nil ? "nil" : "value") vs golden \(e == nil ? "nil" : "value"))")
            }
        }
        for (index, (a, e)) in zip(actual.ticks, expected.ticks).enumerated() {
            if exact ? a.t != e.t : abs(Double(bitPattern: a.t) - Double(bitPattern: e.t)) > 1e-6 {
                note("tick \(index) t: \(Double(bitPattern: a.t)) vs golden \(Double(bitPattern: e.t))")
            }
            comparePoint(index, "truth", a.truth, e.truth)
            comparePoint(index, "solved", a.solved, e.solved)
            comparePoint(index, "projected", a.projected, e.projected)
            let ca = Float(bitPattern: a.confidence), ce = Float(bitPattern: e.confidence)
            if exact ? a.confidence != e.confidence : !(abs(ca - ce) <= Float(ReplayTolerance.probability)) {
                note("tick \(index) confidence [probability]: \(ca) vs golden \(ce)")
            }
            if a.beaconsUsed != e.beaconsUsed { note("tick \(index) beaconsUsed [count]: \(a.beaconsUsed) vs golden \(e.beaconsUsed)") }
            if a.routeRebuild != e.routeRebuild { note("tick \(index) routeRebuild: \(a.routeRebuild) vs golden \(e.routeRebuild)") }
            if a.stopChange != e.stopChange { note("tick \(index) stopChange: \(a.stopChange) vs golden \(e.stopChange)") }
        }
        let a = actual.metrics, e = expected.metrics
        func count(_ name: String, _ x: Int, _ y: Int) {
            if x != y { note("metrics.\(name) [count]: \(x) vs golden \(y)") }
        }
        func real(_ name: String, _ x: UInt64?, _ y: UInt64?, tolerance: (Double) -> Double) {
            switch (x, y) {
            case (nil, nil): return
            case let (x?, y?):
                if x == y { return }
                if exact { note("metrics.\(name): \(Double(bitPattern: x)) vs golden \(Double(bitPattern: y)) (bit patterns)"); return }
                let dx = Double(bitPattern: x), dy = Double(bitPattern: y)
                if !(abs(dx - dy) <= tolerance(dy)) { note("metrics.\(name): \(dx) vs golden \(dy)") }
            default:
                note("metrics.\(name): presence differs")
            }
        }
        let relative: (Double) -> Double = { max(abs($0) * ReplayTolerance.relativeMetric, 1e-6) }
        count("tickCount", a.tickCount, e.tickCount)
        count("rerouteCount", a.rerouteCount, e.rerouteCount)
        count("activeStopChangesWithoutEvent", a.activeStopChangesWithoutEvent, e.activeStopChangesWithoutEvent)
        count("projectedJumps", a.projectedJumps, e.projectedJumps)
        count("lowConfidenceToggles", a.lowConfidenceToggles, e.lowConfidenceToggles)
        count("routeBuildCount", a.routeBuildCount, e.routeBuildCount)
        real("durationSeconds", a.durationSeconds, e.durationSeconds, tolerance: relative)
        real("reroutesPerMinute", a.reroutesPerMinute, e.reroutesPerMinute, tolerance: relative)
        real("maxProjectedStepMeters", a.maxProjectedStepMeters, e.maxProjectedStepMeters) { _ in ReplayTolerance.position }
        real("meanLagMeters", a.meanLagMeters, e.meanLagMeters, tolerance: relative)
        real("p95LagMeters", a.p95LagMeters, e.p95LagMeters, tolerance: relative)
        if a.offRouteDetectionDelays.count != e.offRouteDetectionDelays.count {
            note("metrics.offRouteDetectionDelays [count]: \(a.offRouteDetectionDelays.count) vs golden \(e.offRouteDetectionDelays.count)")
        } else {
            for (index, (x, y)) in zip(a.offRouteDetectionDelays, e.offRouteDetectionDelays).enumerated() {
                real("offRouteDetectionDelays[\(index)]", x, y, tolerance: relative)
            }
        }
        return result
    }

    /// Compares against the committed file, or rewrites it when `UPDATE_GOLDEN=1`.
    static func assertMatchesGolden(
        name: String,
        lines: [String],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let url = fileURL(name)
        if updateRequested {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
            return
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            XCTFail("Missing golden file \(url.lastPathComponent). Record it from the unchanged code with UPDATE_GOLDEN=1.", file: file, line: line)
            return
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        let expectedLines = text.split(whereSeparator: \.isNewline).map(String.init)
        let expected = try parse(expectedLines)
        let actual = try parse(lines)
        let exact = expected.header.platform == currentPlatform
        let found = differences(actual: actual, expected: expected, exact: exact)
        XCTAssertTrue(
            found.isEmpty,
            "\(name) differs from golden (\(exact ? "exact" : "tolerance") on \(currentPlatform), golden recorded on \(expected.header.platform)):\n"
                + found.joined(separator: "\n"),
            file: file, line: line
        )
    }
}
