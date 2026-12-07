import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Proof for the app wiring of `add-positioning-strategy-interface` (tasks 6.2 and 6.4): the sequence of calls that
/// `BeaconManager` now makes on a `PositionEstimating` (observe, estimate, beaconReadings, reset, reconfigure,
/// calibrate) gives bit-identical results to the chain it called directly before the wiring (RSSI buffer,
/// measurement store, `PositioningPipeline`). `LegacyChain` is a copy of that old `BeaconManager` code; it is the
/// reference and must not be changed to make a test pass.
/// What this does NOT cover: CoreBluetooth and CoreLocation delivery, timer timing, the SwiftUI side. Only a device does.
final class BeaconManagerAdapterParityTests: XCTestCase {
    /// The old `BeaconManager` members `rssiSamples`, `measurementStore`, `positioningPipeline` and their use.
    private final class LegacyChain {
        let config: StabilizedNavigationConfig
        let store: BeaconMeasurementStore
        var samples = RSSISampleBuffer()
        var pipeline: PositioningPipeline
        var beaconNames: [String]

        init(context: PositioningStrategyContext) {
            config = context.config
            store = BeaconMeasurementStore(config: context.config.beacon)
            beaconNames = context.beacons.map(\.name)
            store.syncBeacons(context.beacons, referenceRSSI: context.referenceRSSI)
            pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
        }

        /// `recordBeaconSample` (the app guards 0 and 127 in `didDiscover`) and the ranging callback.
        func observe(_ o: BeaconObservation) {
            switch o.source {
            case .rssi:
                guard o.rssi != 0, o.rssi != 127 else { return }
                samples.record(name: o.beacon, rssi: o.rssi, timestamp: o.t, txPower: o.txPower, measuredPower: o.measuredPower)
            case .ranging:
                store.recordRanging(
                    beaconName: o.beacon,
                    accuracy: o.accuracy ?? 0,
                    rssi: o.rssi,
                    quality: PositioningPipeline.rangingQuality(
                        rssi: o.rssi, accuracy: o.accuracy ?? 0, proximity: o.proximity ?? .unknown, config: config.beacon
                    ),
                    timestamp: o.t
                )
            }
        }

        /// `processBufferAndCalculate`: tick, then empty the samples.
        func tick(at time: TimeInterval) -> (tick: PositioningTick, beaconsUsed: Int) {
            let tick = pipeline.tick(beaconNames: beaconNames, samples: samples, at: time)
            samples.removeSamples()
            return (tick, store.activeMeasurements(at: time).count)
        }

        /// `refreshBeaconUI` as it read the store and the buffer.
        func readings(at time: TimeInterval) -> [String: BeaconReading] {
            var result: [String: BeaconReading] = [:]
            for name in beaconNames {
                guard let selected = store.selection(for: name, at: time) else { continue }
                let m = selected.measurement
                result[name] = BeaconReading(
                    rssi: m.rssi,
                    distanceMeters: m.distanceMeters,
                    lastSeenAt: m.lastSeenAt,
                    quality: m.quality,
                    txPower: selected.source == .rssi ? samples.txPower[name] : nil
                )
            }
            return result
        }

        /// `rebuildNavigationPipeline`: a new pipeline over the same long-lived store.
        func rebuild(context: PositioningStrategyContext) {
            store.syncBeacons(context.beacons, referenceRSSI: context.referenceRSSI)
            beaconNames = context.beacons.map(\.name)
            pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
        }

        /// `clearBeaconMeasurements` (the part that touched the pipeline inputs).
        func clear() {
            samples.removeAll()
            store.clearMeasurements()
            pipeline.clearSolverSeed()
        }
    }

    private func demoLayout() throws -> LayoutData {
        try TestLayouts.demoSupermarket(beaconSpacing: 8)
    }

    private func stop(_ id: String, _ x: Float, _ y: Float) -> RecordedStop {
        RecordedStop(id: id, title: id, x: x, y: y)
    }

    private func fixture() throws -> (records: [MeasurementRecord], layout: LayoutData) {
        let directory = GoldenTrace.directory.deletingLastPathComponent().appendingPathComponent("synthetic", isDirectory: true)
        let text = try String(contentsOf: directory.appendingPathComponent("synthetic-testraum-2026-10-19-1.jsonl"), encoding: .utf8)
        let layoutData = try Data(contentsOf: directory.appendingPathComponent("layout-synthetic-testraum.json"))
        let layout = try JSONDecoder().decode(LayoutData.self, from: layoutData)
        return (measurements(try NavigationRecordLine.parse(jsonl: text)), layout)
    }

    private func measurements(_ lines: [NavigationRecordLine]) -> [MeasurementRecord] {
        lines.compactMap { line in
            if case .measurement(let record) = line { return record }
            return nil
        }.sorted { $0.t < $1.t }
    }

    /// Mixed ranging and RSSI input with advertised tx power and measured-power bytes (valid and invalid), plus 0 and 127.
    private func mixedWalk(layout: LayoutData) -> [BeaconObservation] {
        var rssiWalk = SyntheticRecording(layout: layout, seed: 11)
        rssiWalk.signalModel = .legacyCircular
        rssiWalk.source = .rssi
        rssiWalk.event(.startTour, plan: [stop("A", 30.5, 9.5)])
        rssiWalk.walk([SIMD2(2.5, 9.5), SIMD2(30.5, 9.5)], speed: 1.2)
        var rangingWalk = SyntheticRecording(layout: layout, seed: 12)
        rangingWalk.signalModel = .legacyCircular
        rangingWalk.source = .ranging
        rangingWalk.walk([SIMD2(30.5, 9.5), SIMD2(30.5, 24.5)], speed: 1.2)
        let first = measurements(rssiWalk.lines)
        let shift = (first.last?.t ?? 0) + 1 - (measurements(rangingWalk.lines).first?.t ?? 0)
        let second = measurements(rangingWalk.lines).map { record -> MeasurementRecord in
            var moved = record
            moved.t += shift
            return moved
        }
        var observations: [BeaconObservation] = []
        for (index, record) in (first + second).enumerated() {
            var o = BeaconObservation(record)
            if o.source == .rssi {
                if index % 3 == 0 { o.measuredPower = -62 }
                if index % 7 == 0 { o.measuredPower = 5 } // invalid byte: both chains must skip it
                if index % 5 == 0 { o.txPower = -58 }
                if index % 41 == 0 { o.rssi = 127 }
                if index % 43 == 0 { o.rssi = 0 }
            }
            observations.append(o)
        }
        return observations
    }

    private enum Step {
        case rebuild
        case applyLayout
        case calibrate(SIMD2<Float>)
    }

    /// Runs the old chain and the strategy side by side and compares every tick, all debug readings and calibrate.
    private func assertParity(
        _ observations: [BeaconObservation],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        steps: [Int: Step] = [:],
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> Int {
        let context = PositioningStrategyContext(layout: layout, config: config)
        let legacy = LegacyChain(context: context)
        let strategy = try PositioningStrategyRegistry.make(id: .trilateration, context: context)
        let interval = config.beacon.updateIntervalSeconds
        let start = observations.first?.t ?? 0
        let end = observations.last?.t ?? 0
        var cursor = 0
        var tickIndex = 0
        var time = start + interval
        var compared = 0
        var live = 0
        while time <= end + interval {
            while cursor < observations.count, observations[cursor].t <= time {
                legacy.observe(observations[cursor])
                strategy.observe(observations[cursor])
                cursor += 1
            }
            switch steps[tickIndex] {
            case .rebuild?:
                legacy.rebuild(context: context)
                strategy.reconfigure(context)
            case .applyLayout?:
                legacy.clear()
                strategy.reset()
                legacy.rebuild(context: context)
                strategy.reconfigure(context)
            case .calibrate(let point)?:
                let expected = legacy.pipeline.calibrate(to: point, at: time)
                XCTAssertEqual(strategy.calibrate(to: point, at: time), expected, "tick \(tickIndex) calibrate", file: file, line: line)
            case nil:
                break
            }
            let reference = legacy.tick(at: time)
            let estimate = strategy.estimate(at: time)
            let label = "tick \(tickIndex) t=\(time)"
            XCTAssertEqual(estimate.t, reference.tick.timestamp, label, file: file, line: line)
            XCTAssertEqual(estimate.point, reference.tick.projectedPoint, "\(label) point", file: file, line: line)
            XCTAssertEqual(estimate.rawPoint, reference.tick.solvedPoint, "\(label) raw", file: file, line: line)
            XCTAssertEqual(estimate.confidence.bitPattern, reference.tick.confidence.bitPattern, "\(label) confidence", file: file, line: line)
            XCTAssertEqual(estimate.wasHeld, reference.tick.wasHeld, "\(label) held", file: file, line: line)
            XCTAssertEqual(estimate.display, reference.tick.display, "\(label) display", file: file, line: line)
            XCTAssertEqual(estimate.beaconsUsed, reference.beaconsUsed, "\(label) beacons", file: file, line: line)
            XCTAssertEqual(strategy.beaconReadings(at: time), legacy.readings(at: time), "\(label) readings", file: file, line: line)
            if estimate.point != nil { live += 1 }
            compared += 1
            tickIndex += 1
            time += interval
        }
        XCTAssertGreaterThan(live, compared / 4, "the case must produce positions, not only empty ticks", file: file, line: line)
        return compared
    }

    func testRecordedRangingFixtureMatchesTheOldChainIncludingLayoutRebuildAndCalibrate() throws {
        let (records, layout) = try fixture()
        let observations = records.map(BeaconObservation.init)
        let ticks = try assertParity(
            observations,
            layout: layout,
            steps: [60: .rebuild, 120: .applyLayout, 160: .calibrate(SIMD2(3, 3)), 200: .rebuild]
        )
        XCTAssertGreaterThan(ticks, 220)
    }

    func testMixedRSSIAndRangingWithMeasuredPowerBytesMatchesTheOldChain() throws {
        let layout = try demoLayout()
        let observations = mixedWalk(layout: layout)
        XCTAssertTrue(observations.contains { $0.measuredPower != nil })
        XCTAssertTrue(observations.contains { $0.rssi == 127 })
        let ticks = try assertParity(
            observations,
            layout: layout,
            steps: [25: .rebuild, 50: .applyLayout, 80: .calibrate(SIMD2(14.5, 9.5))]
        )
        XCTAssertGreaterThan(ticks, 90)
    }

    func testSameOutputAsTheReplayOnTheFixtureWithoutAppSideEvents() throws {
        // The strategy loop of the app equals `NavigationReplay` (golden traces), so the parity above also pins the replay.
        let (records, layout) = try fixture()
        var replayed: [ReplayTick] = []
        _ = NavigationReplay.run(
            recording: records.map { .measurement($0) },
            layout: layout,
            onTick: { replayed.append($0) }
        )
        let context = PositioningStrategyContext(layout: layout)
        let strategy = try PositioningStrategyRegistry.make(id: .trilateration, context: context)
        var cursor = 0
        for tick in replayed {
            while cursor < records.count, records[cursor].t <= tick.t {
                strategy.observe(BeaconObservation(records[cursor]))
                cursor += 1
            }
            let estimate = strategy.estimate(at: tick.t)
            XCTAssertEqual(estimate.point, tick.projected)
            XCTAssertEqual(estimate.rawPoint, tick.solved)
            XCTAssertEqual(estimate.confidence, tick.confidence)
            XCTAssertEqual(estimate.beaconsUsed, tick.beaconsUsed)
        }
        XCTAssertGreaterThan(replayed.count, 100)
    }
}
