import Foundation
import IndooroModels
import IndooroNavigation
import IndooroNavigationTestKit
import XCTest
#if canImport(Darwin)
import Darwin
#endif

/// Information values only (no assertion on timing): P50/P95 of one update and the memory delta for the demo layout
/// with 40 beacons and 17 offsets. The binding measurement is Instruments on a device (task 6.3, open).
/// `INDOORO_GRIDBAYES_PERF_UPDATES` overrides the number of updates (default 1000; 100 in debug builds, where the
/// numbers are not representative).
final class GridBayesPerformanceTests: XCTestCase {
    private func residentBytes() -> Int? {
        #if canImport(Darwin)
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int(info.resident_size) : nil
        #else
        guard let text = try? String(contentsOfFile: "/proc/self/statm", encoding: .utf8) else { return nil }
        let fields = text.split(separator: " ")
        guard fields.count > 1, let pages = Int(fields[1]) else { return nil }
        return pages * 4096
        #endif
    }

    func testThousandUpdatesOnTheDemoLayout() throws {
        #if DEBUG
        let defaultUpdates = 100
        #else
        let defaultUpdates = 1000
        #endif
        let updates = Int(ProcessInfo.processInfo.environment["INDOORO_GRIDBAYES_PERF_UPDATES"] ?? "") ?? defaultUpdates

        // 40 beacons: spacing 5.4 m on the demo layout gives the grid; take the first 40 in layout order
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 4)
        var context = PositioningStrategyContext(layout: layout)
        context.beacons = Array(context.beacons.prefix(40))
        let before = residentBytes()
        let buildStart = Date()
        let estimator = try GridBayesEstimator(context: context, cache: GridBayesModelCache())
        let buildSeconds = Date().timeIntervalSince(buildStart)
        let cells = estimator.cellCount
        let beaconCount = estimator.model.beacons.count

        // a walk along the cells in row-major steps; the nearest 8 beacons are heard, the others are silent
        var times: [Double] = []
        times.reserveCapacity(updates)
        for k in 0..<updates {
            let cell = (k * 7) % cells
            let heard = (0..<beaconCount).sorted {
                let a = hypot(estimator.model.beacons[$0].x - estimator.model.centreX[cell], estimator.model.beacons[$0].y - estimator.model.centreY[cell])
                let b = hypot(estimator.model.beacons[$1].x - estimator.model.centreX[cell], estimator.model.beacons[$1].y - estimator.model.centreY[cell])
                return a < b
            }.prefix(8)
            let observations = heard.map { (beacon: estimator.model.beacons[$0].name, rssi: estimator.model.mu[$0 * cells + cell]) }
            let start = DispatchTime.now().uptimeNanoseconds
            estimator.step(t: Double(k), observations: observations)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        let sorted = times.sorted()
        func percentile(_ p: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))] }
        let after = residentBytes()
        let delta = (before != nil && after != nil) ? Double(after! - before!) / 1_048_576 : .nan
        print("GRIDBAYES performance (SIMULATED trace, host CPU, not a device): cells N=\(cells), beacons=\(beaconCount), offsets=\(estimator.offsetCount), updates=\(updates), model build \(String(format: "%.0f", buildSeconds * 1000)) ms, update P50 \(String(format: "%.2f", percentile(0.5))) ms, P95 \(String(format: "%.2f", percentile(0.95))) ms, max \(String(format: "%.2f", sorted.last ?? 0)) ms, resident delta \(String(format: "%.1f", delta)) MB")
        XCTAssertGreaterThan(cells, 0)
        XCTAssertEqual(estimator.joint0Sum, 1.0, accuracy: 1e-9)
    }
}

private extension GridBayesEstimator {
    var joint0Sum: Double { cellMarginal.reduce(0, +) }
}
