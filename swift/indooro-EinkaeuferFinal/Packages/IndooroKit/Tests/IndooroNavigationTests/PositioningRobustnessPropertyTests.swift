import XCTest
import IndooroModels
import IndooroNavigationTestKit
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Properties P1 to P8 of design D5 (add-positioning-outlier-and-stale-beacon-handling). Seeded, 200 cases each, no
/// new dependency. Replay one case: `INDOORO_PROPERTY_SEED=<seed> swift test --filter PositioningRobustnessPropertyTests`.
final class PositioningRobustnessPropertyTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 40, height: 60)

    private func config(flag: Bool) -> BeaconPositioningConfig {
        var config = BeaconPositioningConfig()
        config.outlierRejection = flag
        return config
    }

    private func solver(flag: Bool) -> BeaconPositionSolver {
        BeaconPositionSolver(bounds: bounds, config: config(flag: flag))
    }

    /// 4 to 8 beacons spread around `truth` (angular jitter, 3 to 10.5 m), inside the bounds, distances noise-free.
    private func scene(_ rng: inout SplitMix64, count: Int? = nil) -> (truth: SIMD2<Float>, anchors: [(String, SIMD2<Float>)]) {
        let truth = SIMD2<Float>(Float(rng.nextDouble(in: 12...28)), Float(rng.nextDouble(in: 14...46)))
        let n = count ?? rng.nextInt(in: 4...8)
        let base = rng.nextDouble(in: 0...(2 * .pi))
        var anchors: [(String, SIMD2<Float>)] = []
        for index in 0..<n {
            let angle = base + Double(index) * 2 * .pi / Double(n) + rng.nextDouble(in: -0.25...0.25)
            let radius = Float(rng.nextDouble(in: 3...10.5))
            anchors.append(("B\(index + 1)", truth + radius * SIMD2<Float>(Float(cos(angle)), Float(sin(angle)))))
        }
        return (truth, anchors)
    }

    private func measurements(_ scene: (truth: SIMD2<Float>, anchors: [(String, SIMD2<Float>)]), noise: Double, _ rng: inout SplitMix64) -> [BeaconAnchorMeasurement] {
        scene.anchors.map { name, anchor in
            BeaconAnchorMeasurement(
                beaconName: name, anchorPoint: anchor,
                distanceMeters: max(0.4, simd_length(anchor - scene.truth) + Float(rng.nextDouble(in: -noise...noise))),
                quality: 1, ageSeconds: 0
            )
        }
    }

    private func isFinite(_ point: SIMD2<Float>) -> Bool { point.x.isFinite && point.y.isFinite }

    private func randomInput(_ rng: inout SplitMix64) -> [BeaconAnchorMeasurement] {
        (0..<rng.nextInt(in: 0...12)).map { index in
            let distance: Float
            switch rng.nextInt(in: 0...9) {
            case 0: distance = .nan
            case 1: distance = .infinity
            case 2: distance = -Float(rng.nextDouble(in: 0...5))
            case 3: distance = 0
            case 4: distance = Float(rng.nextDouble(in: 11...50))
            default: distance = Float(rng.nextDouble(in: 0.3...11))
            }
            let quality: Float = [0, -1, 0.5, 1, 7].randomElement(using: &rng) ?? 1
            let age: Float = [0, -5, 0.5, 1.9, 1e6, .infinity, .nan].randomElement(using: &rng) ?? 0
            let name = rng.nextInt(in: 0...5) == 0 ? "B1" : "B\(index + 1)" // duplicates
            return BeaconAnchorMeasurement(
                beaconName: name,
                anchorPoint: SIMD2(Float(rng.nextDouble(in: 0...40)), Float(rng.nextDouble(in: 0...60))),
                distanceMeters: distance, quality: quality, ageSeconds: age
            )
        }
    }

    private func usableCount(_ input: [BeaconAnchorMeasurement]) -> Int {
        input.filter { $0.distanceMeters.isFinite && $0.distanceMeters >= 0.35 && $0.distanceMeters <= 11 && $0.quality > 0 }.count
    }

    // P1 finiteness and bounds, P3 at least three beacons used, three usable are never reduced.
    func testP1P3FiniteInsideBoundsAndAtLeastThreeBeacons() {
        assertProperty(forAll("P1P3", iterations: 200) { rng, _ in
            let input = randomInput(&rng)
            for flag in [false, true] {
                guard let estimate = solver(flag: flag).solve(measurements: input) else {
                    if usableCount(input) >= 3 { return "flag \(flag): nil with \(usableCount(input)) usable" }
                    continue
                }
                guard isFinite(estimate.point) else { return "flag \(flag): point not finite \(estimate.point)" }
                guard estimate.point.x >= 0, estimate.point.x <= 40, estimate.point.y >= 0, estimate.point.y <= 60 else {
                    return "flag \(flag): point outside bounds \(estimate.point)"
                }
                guard estimate.confidence >= 0, estimate.confidence <= 1 else { return "flag \(flag): confidence \(estimate.confidence)" }
                guard estimate.usedBeaconCount >= 3 else { return "flag \(flag): used \(estimate.usedBeaconCount)" }
                if usableCount(input) == 3, estimate.droppedBeaconName != nil { return "dropped with three usable" }
                if !flag, estimate.droppedBeaconName != nil { return "dropped with flag off" }
            }
            return nil
        })
    }

    // P2 permutation invariance.
    func testP2PermutationInvariance() {
        assertProperty(forAll("P2", iterations: 200) { rng, _ in
            var input = randomInput(&rng)
            if rng.nextBool() { // half of the cases: a consistent scene with one spike (the rejecting branch)
                let s = scene(&rng)
                input = measurements(s, noise: 0.2, &rng)
                input[0] = BeaconAnchorMeasurement(
                    beaconName: input[0].beaconName, anchorPoint: input[0].anchorPoint,
                    distanceMeters: min(11, input[0].distanceMeters + 8), quality: 1, ageSeconds: 0
                )
            }
            let shuffled = rng.shuffle(input)
            for flag in [false, true] {
                let a = solver(flag: flag).solve(measurements: input)
                let b = solver(flag: flag).solve(measurements: shuffled)
                if (a == nil) != (b == nil) { return "flag \(flag): nil mismatch" }
                guard let a, let b else { continue }
                if simd_length(a.point - b.point) > 1e-3 { return "flag \(flag): \(a.point) vs \(b.point)" }
                if a.droppedBeaconName != b.droppedBeaconName { return "flag \(flag): dropped \(String(describing: a.droppedBeaconName)) vs \(String(describing: b.droppedBeaconName))" }
            }
            return nil
        })
    }

    // P4 clean data unchanged by the flag.
    func testP4CleanDataIsUnchangedByTheFlag() {
        assertProperty(forAll("P4", iterations: 200) { rng, _ in
            let s = scene(&rng)
            let input = measurements(s, noise: rng.nextDouble(in: 0...0.3), &rng)
            let on = solver(flag: true).solve(measurements: input)
            let off = solver(flag: false).solve(measurements: input)
            guard let on, let off else { return on == nil && off == nil ? nil : "nil mismatch" }
            if on.droppedBeaconName != nil { return "dropped \(on.droppedBeaconName ?? "")" }
            if on.point != off.point || on.residualMeters != off.residualMeters || on.confidence != off.confidence || on.usedBeaconCount != off.usedBeaconCount {
                return "result differs"
            }
            return nil
        })
    }

    /// Bound (metres) by which a spiked solve with the flag may exceed the clean solve. `// provisional`: found on
    /// synthetic data, recorded in `NavigationFixtures/BASELINE.md` (simulated, not a field figure).
    static let spikeErrorBoundMeters: Float = 2.0 // provisional

    // P5 spiked data never worse with the flag.
    func testP5SpikeIsNeverSolvedWorseWithTheFlag() {
        var worstExcess: Float = 0
        assertProperty(forAll("P5", iterations: 200) { rng, _ in
            let s = scene(&rng, count: rng.nextInt(in: 4...8))
            var input = measurements(s, noise: 0.2, &rng)
            let victim = rng.nextInt(in: 0...(input.count - 1))
            input[victim] = BeaconAnchorMeasurement(
                beaconName: input[victim].beaconName, anchorPoint: input[victim].anchorPoint,
                distanceMeters: input[victim].distanceMeters + Float(rng.nextDouble(in: 3...12)), quality: 1, ageSeconds: 0
            )
            let clean = solver(flag: true).solve(measurements: measurements(s, noise: 0, &rng))
            guard let on = solver(flag: true).solve(measurements: input), let off = solver(flag: false).solve(measurements: input),
                  let clean else { return "nil result" }
            let errorOn = simd_length(on.point - s.truth), errorOff = simd_length(off.point - s.truth)
            if errorOn > errorOff + 1e-4 { return "on \(errorOn) worse than off \(errorOff)" }
            let excess = errorOn - simd_length(clean.point - s.truth)
            worstExcess = max(worstExcess, excess)
            if excess > Self.spikeErrorBoundMeters { return "on \(errorOn) exceeds clean by \(excess)" }
            return nil
        })
        print("P5 worst excess over clean error (simulated, provisional): \(worstExcess) m")
    }

    // P6 gate legality.
    func testP6WalkingSpeedIsNeverGatedAndAPersistentStepIsAcceptedAtTheConfirmingReading() {
        assertProperty(forAll("P6", iterations: 200) { rng, _ in
            var config = BeaconPositioningConfig()
            config.outlierRejection = true
            config.filterKind = rng.nextBool() ? .kalman : .timeConstant
            let store = BeaconMeasurementStore(config: config)
            store.syncBeacons([(name: "B1", point: SIMD2(0, 0))])
            let source: BeaconMeasurementSource = rng.nextBool() ? .ranging : .rssi
            func record(_ d: Double, _ t: TimeInterval) {
                if source == .ranging {
                    store.recordRanging(beaconName: "B1", accuracy: d, rssi: -70, quality: 1, timestamp: t)
                } else {
                    store.recordRSSI(beaconName: "B1", rawDistance: d, rssi: -70, quality: 1, timestamp: t)
                }
            }
            let speed = rng.nextDouble(in: 0...1.5)
            var distance = rng.nextDouble(in: 1...4)
            var direction = rng.nextBool() ? 1.0 : -1.0
            var t = 5000.0
            record(distance, t)
            for _ in 0..<rng.nextInt(in: 5...60) {
                let dt = rng.nextDouble(in: 0.2...1.0)
                t += dt
                distance += direction * speed * dt
                if distance > 4 || distance < 1 { direction = -direction; distance = min(4, max(1, distance)) }
                record(distance, t)
                if !store.takeDiagnostics().gatedMeasurements.isEmpty { return "gated at speed \(speed) m/s dt \(dt)" }
            }
            // A persistent step: first reading pending, second accepted.
            let heldBefore = store.measurement(beaconName: "B1", source: source)?.distanceMeters ?? distance
            let stepped = min(11, max(distance * 3, distance + 6)) // the gate compares with the last raw reading
            guard stepped / distance > 2.5, stepped - distance > 2 + 2.5 * 1.0 else { return "step not a spike (last reading \(distance))" }
            // Both step readings within 1 s of the last accepted one: the margin 2 + 2.5 * dt stays below the step.
            t += rng.nextDouble(in: 0.2...0.5)
            record(stepped, t)
            if abs((store.measurement(beaconName: "B1", source: source)?.distanceMeters ?? 0) - heldBefore) > 1e-9 { return "step accepted at the first reading" }
            t += rng.nextDouble(in: 0.2...0.5)
            record(stepped + 0.05, t)
            let accepted = store.measurement(beaconName: "B1", source: source)?.distanceMeters ?? 0
            if abs(accepted - (source == .ranging ? min(11, stepped + 0.05) : stepped + 0.05)) > 1e-6 { return "step not accepted at the confirming reading: \(accepted)" }
            return nil
        })
    }

    // P7 clock steps.
    func testP7NoMeasurementOutsideTheAgeWindowReachesTheSolver() {
        assertProperty(forAll("P7", iterations: 200) { rng, _ in
            var config = BeaconPositioningConfig()
            config.outlierRejection = rng.nextBool()
            config.filterKind = rng.nextBool() ? .kalman : .timeConstant
            let store = BeaconMeasurementStore(config: config)
            let names = ["B1", "B2", "B3", "B4"]
            store.syncBeacons(names.enumerated().map { (name: $1, point: SIMD2<Float>(Float($0) * 5, 3)) })
            var clock = rng.nextDouble(in: 1000...100000)
            for _ in 0..<rng.nextInt(in: 5...40) {
                switch rng.nextInt(in: 0...5) {
                case 0: clock -= rng.nextDouble(in: 0.3...60)
                case 1: clock += rng.nextDouble(in: 2...60)
                default: clock += rng.nextDouble(in: 0.05...0.5)
                }
                for name in names where rng.nextBool() {
                    store.recordRanging(beaconName: name, accuracy: rng.nextDouble(in: 1...9), rssi: -70, quality: 0.8,
                                        timestamp: clock + rng.nextDouble(in: -0.4...0.1))
                }
                let active = store.solveTick(at: clock) { $0 }
                for item in active where item.ageSeconds < 0 { return "negative age \(item.ageSeconds)" }
                for name in names {
                    for source in BeaconMeasurementSource.allCases {
                        guard let m = store.measurement(beaconName: name, source: source) else { continue }
                        let age = clock - m.lastSeenAt
                        if age < -config.clockSkewToleranceSeconds || age >= config.staleMeasurementSeconds {
                            return "\(name) kept with age \(age)"
                        }
                    }
                }
                for item in active {
                    guard let m = store.measurement(beaconName: item.beaconName, source: .ranging) ?? store.measurement(beaconName: item.beaconName, source: .rssi) else {
                        return "active without measurement"
                    }
                    let age = clock - m.lastSeenAt
                    if age < -config.clockSkewToleranceSeconds || age >= config.staleMeasurementSeconds { return "active age \(age)" }
                }
            }
            return nil
        })
    }

    // P8 determinism: two runs of one seed give equal outputs.
    func testP8EqualSeedsGiveEqualResults() {
        func run(_ seed: UInt64) -> [String] {
            var rng = SplitMix64(seed: seed)
            var out: [String] = []
            for _ in 0..<5 {
                let s = scene(&rng)
                var input = measurements(s, noise: 0.3, &rng)
                input[0] = BeaconAnchorMeasurement(
                    beaconName: input[0].beaconName, anchorPoint: input[0].anchorPoint,
                    distanceMeters: min(11, input[0].distanceMeters + 7), quality: 1, ageSeconds: 0
                )
                for flag in [false, true] {
                    let r = solver(flag: flag).solve(measurements: input)
                    out.append("\(String(describing: r?.point)) \(String(describing: r?.droppedBeaconName)) \(String(describing: r?.confidence))")
                }
            }
            return out
        }
        assertProperty(forAll("P8", iterations: 200) { rng, _ in
            let seed = rng.next()
            return run(seed) == run(seed) ? nil : "runs differ for scene seed \(seed)"
        })
    }
}
