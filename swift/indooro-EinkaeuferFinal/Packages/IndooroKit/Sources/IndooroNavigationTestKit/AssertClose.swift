import Foundation
import IndooroModels
import XCTest

/// Tolerance classes for numeric comparisons across platforms (see `TESTING.md`, "Tolerance policy").
/// Same platform and toolchain: compare exactly. Different platforms: use these classes.
public enum ReplayTolerance {
    /// Positions in meters.
    public static let position = 1e-3
    /// Confidence values and probabilities.
    public static let probability = 1e-4
    /// Derived metrics (means, percentiles, rates), relative.
    public static let relativeMetric = 1e-3
}

/// Non-asserting form: true when both are NaN or `abs(actual - expected) <= accuracy`.
public func isClose(_ actual: Double, _ expected: Double, accuracy: Double) -> Bool {
    (actual.isNaN && expected.isNaN) || abs(actual - expected) <= accuracy
}

public func assertClose(
    _ actual: Double, _ expected: Double, accuracy: Double,
    _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    if actual.isNaN && expected.isNaN { return }
    XCTAssertEqual(actual, expected, accuracy: accuracy, message(), file: file, line: line)
}

public func assertClose(
    _ actual: Float, _ expected: Float, accuracy: Float,
    _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    if actual.isNaN && expected.isNaN { return }
    XCTAssertEqual(actual, expected, accuracy: accuracy, message(), file: file, line: line)
}

public func assertClose(
    _ actual: SIMD2<Float>, _ expected: SIMD2<Float>, accuracy: Float,
    _ message: @autoclosure () -> String = "",
    file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertEqual(actual.x, expected.x, accuracy: accuracy, "x \(message())", file: file, line: line)
    XCTAssertEqual(actual.y, expected.y, accuracy: accuracy, "y \(message())", file: file, line: line)
}

/// Platform independent view of the replay metrics that baseline tests compare.
/// `NavigationReplayTests` maps its internal `ReplayMetrics` into this value.
public struct ReplayMetricValues: Equatable {
    public var tickCount: Int
    public var rerouteCount: Int
    public var projectedJumps: Int
    public var lowConfidenceToggles: Int
    public var maxProjectedStepMeters: Double
    public var meanLagMeters: Double?
    public var p95LagMeters: Double?
    public var reroutesPerMinute: Double

    public init(
        tickCount: Int, rerouteCount: Int, projectedJumps: Int, lowConfidenceToggles: Int,
        maxProjectedStepMeters: Double, meanLagMeters: Double?, p95LagMeters: Double?,
        reroutesPerMinute: Double
    ) {
        self.tickCount = tickCount
        self.rerouteCount = rerouteCount
        self.projectedJumps = projectedJumps
        self.lowConfidenceToggles = lowConfidenceToggles
        self.maxProjectedStepMeters = maxProjectedStepMeters
        self.meanLagMeters = meanLagMeters
        self.p95LagMeters = p95LagMeters
        self.reroutesPerMinute = reroutesPerMinute
    }
}

/// Lists every deviation of `actual` from `expected` as a message that names the tolerance class
/// (`[count]`, `[position]`, `[relative metric]`). Empty when everything is within tolerance.
/// Integer counts must be equal; positions use the position class, derived metrics the relative class.
public func replayMetricDeviations(
    _ actual: ReplayMetricValues, _ expected: ReplayMetricValues,
    positionAccuracy: Double = ReplayTolerance.position,
    relativeAccuracy: Double = ReplayTolerance.relativeMetric
) -> [String] {
    var result: [String] = []
    func count(_ name: String, _ a: Int, _ e: Int) {
        if a != e { result.append("[count] \(name): \(a) != \(e)") }
    }
    func absolute(_ name: String, _ a: Double, _ e: Double, _ accuracy: Double, _ cls: String) {
        if a.isNaN && e.isNaN { return }
        if !(abs(a - e) <= accuracy) { result.append("[\(cls)] \(name): \(a) vs \(e), tolerance \(accuracy)") }
    }
    func relative(_ name: String, _ a: Double?, _ e: Double?) {
        switch (a, e) {
        case (nil, nil): return
        case let (a?, e?): absolute(name, a, e, max(abs(e) * relativeAccuracy, 1e-6), "relative metric")
        default: result.append("[relative metric] \(name): \(String(describing: a)) vs \(String(describing: e))")
        }
    }
    count("tickCount", actual.tickCount, expected.tickCount)
    count("rerouteCount", actual.rerouteCount, expected.rerouteCount)
    count("projectedJumps", actual.projectedJumps, expected.projectedJumps)
    count("lowConfidenceToggles", actual.lowConfidenceToggles, expected.lowConfidenceToggles)
    absolute("maxProjectedStepMeters", actual.maxProjectedStepMeters, expected.maxProjectedStepMeters, positionAccuracy, "position")
    relative("meanLagMeters", actual.meanLagMeters, expected.meanLagMeters)
    relative("p95LagMeters", actual.p95LagMeters, expected.p95LagMeters)
    relative("reroutesPerMinute", actual.reroutesPerMinute, expected.reroutesPerMinute)
    return result
}

public func assertReplayMetricsClose(
    _ actual: ReplayMetricValues, _ expected: ReplayMetricValues,
    positionAccuracy: Double = ReplayTolerance.position,
    relativeAccuracy: Double = ReplayTolerance.relativeMetric,
    file: StaticString = #filePath, line: UInt = #line
) {
    for deviation in replayMetricDeviations(actual, expected, positionAccuracy: positionAccuracy, relativeAccuracy: relativeAccuracy) {
        XCTFail(deviation, file: file, line: line)
    }
}
