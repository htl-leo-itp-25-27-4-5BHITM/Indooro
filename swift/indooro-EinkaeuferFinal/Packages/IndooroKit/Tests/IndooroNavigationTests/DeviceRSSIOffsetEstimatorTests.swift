import Foundation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// Paired estimator and provenance rules of device-rssi-calibration. All inputs are built in memory from known
/// offsets (origin `simulated` or `external` as stated per test); nothing here is a measurement.
final class DeviceRSSIOffsetEstimatorTests: XCTestCase {
    // MARK: Input builder

    /// One cell centre per index: (index + 0.5, 0.5), 1 m cells in a row.
    private func cellCentre(_ index: Int) -> (x: Float, y: Float) { (Float(index) + 0.5, 0.5) }

    /// A stationary dwell of 10 s per cell (truth hold), `samples` readings per beacon inside the hold.
    /// `value(beacon, cell, sample)` gives the RSSI; `nil` skips the reading.
    private func input(
        name: String = "rec", receiver: String?, deviceModel: String? = nil, origin: RecordingOrigin? = .simulated,
        schema: String = "indooro-recording/3", session: Bool = true,
        cells: [Int] = Array(0..<10), beacons: [String] = ["B1", "B2", "B3", "B4"], samples: Int = 5,
        source: MeasurementSourceKind = .ranging,
        value: (String, Int, Int) -> Int? = { beacon, cell, _ in -60 - 3 * cell - (Int(beacon.dropFirst()) ?? 0) }
    ) -> DeviceOffsetInput {
        var lines: [NavigationRecordLine] = []
        if session {
            lines.append(.session(SessionRecord(
                t: 0, schema: schema, deviceModel: deviceModel, origin: origin, receiver: receiver
            )))
        }
        for (slot, cell) in cells.enumerated() {
            let start = 100.0 + Double(slot) * 30
            let c = cellCentre(cell)
            lines.append(.truth(TruthRecord(t: start, x: c.x, y: c.y)))
            for sample in 0..<samples {
                for beacon in beacons {
                    guard let rssi = value(beacon, cell, sample) else { continue }
                    lines.append(.measurement(MeasurementRecord(
                        t: start + 1 + Double(sample), source: source, beacon: beacon, rssi: rssi
                    )))
                }
            }
            lines.append(.truth(TruthRecord(t: start + 10, x: c.x, y: c.y)))
        }
        return DeviceOffsetInput(name: name, lines: lines)
    }

    private func fit(_ inputs: [DeviceOffsetInput], reference: String = "R") throws -> DeviceOffsetFit {
        try DeviceRSSIOffsetEstimator.fit(inputs, reference: reference)
    }

    private func entry(_ fit: DeviceOffsetFit, _ receiver: String, _ source: MeasurementSourceKind = .ranging) -> DeviceRSSIOffsetEntry? {
        fit.table.entries.first { $0.receiver == receiver && $0.source == source }
    }

    // MARK: Statistics helpers

    func testMedianOddAndEven() {
        XCTAssertEqual(DeviceRSSIOffsetEstimator.median([3, 1, 2]), 2)
        XCTAssertEqual(DeviceRSSIOffsetEstimator.median([4, 1, 3, 2]), 2.5)
        XCTAssertEqual(DeviceRSSIOffsetEstimator.median([7]), 7)
        XCTAssertEqual(DeviceRSSIOffsetEstimator.median([-8, -8, 17]), -8)
    }

    func testMedianAbsoluteDeviationOddAndEven() {
        // values 1 2 3 4 100: median 3, deviations 2 1 0 1 97 -> sorted 0 1 1 2 97 -> MAD 1
        XCTAssertEqual(DeviceRSSIOffsetEstimator.mad([1, 2, 3, 4, 100]), 1)
        // values 1 2 3 4: median 2.5, deviations 1.5 .5 .5 1.5 -> median 1.0
        XCTAssertEqual(DeviceRSSIOffsetEstimator.mad([1, 2, 3, 4]), 1.0)
        XCTAssertEqual(DeviceRSSIOffsetEstimator.mad([5, 5, 5]), 0)
    }

    func testDefaultLimitsAreTheSpecValues() {
        let limits = DeviceRSSIOffsetEstimator.Limits()
        XCTAssertEqual(limits.maxTruthGapS, 2.0)
        XCTAssertEqual(limits.minSamplesPerCell, 3)
        XCTAssertEqual(limits.minPairs, 30)
        XCTAssertEqual(limits.minBeacons, 3)
        XCTAssertEqual(limits.minCells, 8)
    }

    // MARK: Paired estimator

    func testExactOffsetIsRecovered() throws {
        let reference = input(receiver: "R")
        let other = input(receiver: "P", value: { b, c, s in
            (-60 - 3 * c - (Int(b.dropFirst()) ?? 0)) - 8
        })
        let result = try fit([reference, other])
        let p = try XCTUnwrap(entry(result, "P"))
        XCTAssertEqual(p.offsetDb, -8.0)
        XCTAssertEqual(p.sigmaDb, 0.0)
        XCTAssertEqual(p.standardErrorDb, 0.0)
        XCTAssertEqual(p.pairs, 40)
        XCTAssertEqual(p.beacons, 4)
        XCTAssertEqual(p.cells, 10)
        XCTAssertTrue(result.rejections.isEmpty)
        let r = try XCTUnwrap(entry(result, "R"))
        XCTAssertEqual([r.offsetDb, r.sigmaDb, r.standardErrorDb], [0, 0, 0])
        XCTAssertEqual([r.pairs, r.beacons, r.cells], [0, 0, 0])
        XCTAssertEqual(result.table.reference, "R")
        XCTAssertEqual(result.table.origin, .simulated)
        XCTAssertEqual(result.producedEntries, 1)
        XCTAssertNoThrow(try result.table.encoded())
    }

    func testOutlyingKeysDoNotMoveTheMedian() throws {
        let reference = input(receiver: "R")
        // 8 of 40 keys (20 percent): beacons B1 on cells 0...7 are raised by 25 dB on top of the -8 dB offset.
        let other = input(receiver: "P", value: { b, c, s in
            let base = (-60 - 3 * c - (Int(b.dropFirst()) ?? 0)) - 8
            return (b == "B1" && c < 8) ? base + 25 : base
        })
        let p = try XCTUnwrap(entry(try fit([reference, other]), "P"))
        XCTAssertEqual(p.offsetDb, -8.0)
        XCTAssertEqual(p.sigmaDb, 0.0)
        XCTAssertEqual(p.pairs, 40)
    }

    func testTooLittleOverlapIsRejected() throws {
        let reference = input(receiver: "R")
        let other = input(receiver: "P", cells: [0, 1, 2])   // 3 cells x 4 beacons = 12 shared keys
        let result = try fit([reference, other])
        XCTAssertNil(entry(result, "P"))
        XCTAssertTrue(result.rejections.contains(DeviceRSSIOffsetEstimator.Rejection(receiver: "P", source: .ranging, reason: .tooFewPairs)))
        XCTAssertTrue(result.rejections.contains(DeviceRSSIOffsetEstimator.Rejection(receiver: "P", source: .ranging, reason: .tooFewCells)))
        XCTAssertEqual(result.producedEntries, 0)
    }

    func testTooFewBeaconsIsRejected() throws {
        let reference = input(receiver: "R", cells: Array(0..<20), beacons: ["B1", "B2"])
        let other = input(receiver: "P", cells: Array(0..<20), beacons: ["B1", "B2"])
        let result = try fit([reference, other])   // 40 pairs, 2 beacons, 20 cells
        XCTAssertNil(entry(result, "P"))
        XCTAssertEqual(result.rejections.map(\.reason), [.tooFewBeacons])
    }

    func testSourcesAreNotMixed() throws {
        let reference = input(receiver: "R", source: .ranging)
        let other = input(receiver: "P", source: .rssi)
        let result = try fit([reference, other])
        XCTAssertNil(entry(result, "P", .rssi))
        XCTAssertNil(entry(result, "P", .ranging))
        XCTAssertEqual(result.producedEntries, 0)
    }

    func testSourcesAreFittedSeparately() throws {
        let both: (Int) -> [DeviceOffsetInput] = { shift in
            [MeasurementSourceKind.ranging, .rssi].map { source in
                self.input(receiver: shift == 0 ? "R" : "P", source: source, value: { b, c, _ in
                    (-60 - 3 * c - (Int(b.dropFirst()) ?? 0)) + (source == .ranging ? shift : 2 * shift)
                })
            }
        }
        // Same receiver appears in two recordings (one per source); the lines are pooled per receiver.
        let result = try fit(both(0) + both(-4))
        XCTAssertEqual(entry(result, "P", .ranging)?.offsetDb, -4.0)
        XCTAssertEqual(entry(result, "P", .rssi)?.offsetDb, -8.0)
        XCTAssertNotNil(entry(result, "R", .ranging))
        XCTAssertNotNil(entry(result, "R", .rssi))
    }

    func testTruthRuleHoldInterpolationAndGap() throws {
        // Reference: one hold at cell 0 (t 100...110), readings at t 101...105 inside it.
        // Other receiver: same readings in the hold, plus readings 5 s after the first of two truth records that
        // are 10 s apart at different positions (no hold, gap above 2.0 s -> skipped and counted).
        let reference = input(receiver: "R", cells: [0], beacons: ["B1"], samples: 5)
        var lines: [NavigationRecordLine] = [.session(SessionRecord(t: 0, schema: "indooro-recording/3", origin: .simulated, receiver: "P"))]
        lines.append(.truth(TruthRecord(t: 100, x: 0.5, y: 0.5)))
        lines.append(.truth(TruthRecord(t: 110, x: 0.5, y: 0.5)))
        for k in 0..<5 { lines.append(.measurement(MeasurementRecord(t: 101 + Double(k), source: .ranging, beacon: "B1", rssi: -70))) }
        lines.append(.truth(TruthRecord(t: 200, x: 5.5, y: 0.5)))
        lines.append(.truth(TruthRecord(t: 210, x: 8.5, y: 0.5)))
        for k in 0..<4 { lines.append(.measurement(MeasurementRecord(t: 205 + Double(k) * 0.1, source: .ranging, beacon: "B1", rssi: -70))) }
        let result = try fit([reference, DeviceOffsetInput(name: "p", lines: lines)], reference: "R")
        XCTAssertEqual(result.skipped.noTruth, 4)
        XCTAssertEqual(result.skipped.invalidRSSI, 0)
        // Only the key of the hold was used: far too few pairs for an entry, and the rejection says so.
        XCTAssertNil(entry(result, "P"))
        XCTAssertTrue(result.rejections.contains { $0.reason == .tooFewPairs })
    }

    func testTruthRuleHoldReadingsArePairedAndGapReadingsAddNone() throws {
        // Hold readings are raised to the estimator's own minimum (limits read, no magic number): holds at
        // `minCells` cells, `ceil(minPairs / minCells)` beacons (at least `minBeacons`) -> pairs = beacons * cells.
        let limits = DeviceRSSIOffsetEstimator.Limits()
        let cells = limits.minCells
        let beaconCount = max(limits.minBeacons, (limits.minPairs + cells - 1) / cells)
        let beacons = (1...beaconCount).map { "B\($0)" }
        let cellList = Array(0..<cells)
        let expectedPairs = beaconCount * cells
        XCTAssertGreaterThanOrEqual(expectedPairs, limits.minPairs)
        let offset = -4
        let ref = input(receiver: "R", cells: cellList, beacons: beacons, samples: limits.minSamplesPerCell)
        let other = input(receiver: "P", cells: cellList, beacons: beacons, samples: limits.minSamplesPerCell) { b, c, _ in
            -60 - 3 * c - (Int(b.dropFirst()) ?? 0) + offset
        }
        // Gap: two truth records 10 s apart at other positions, 4 readings 5 s after the first. The reference has a
        // hold with B1 at the cell an interpolation would land in (7, 3), so a wrongly used gap would add a pair.
        var refLines = ref.lines
        refLines.append(.truth(TruthRecord(t: 1000, x: 7.5, y: 3.5)))
        refLines.append(.truth(TruthRecord(t: 1010, x: 7.5, y: 3.5)))
        for k in 0..<limits.minSamplesPerCell {
            refLines.append(.measurement(MeasurementRecord(t: 1001 + Double(k), source: .ranging, beacon: "B1", rssi: -70)))
        }
        var lines = other.lines
        lines.append(.truth(TruthRecord(t: 1000, x: 5.5, y: 3.5)))
        lines.append(.truth(TruthRecord(t: 1010, x: 8.5, y: 3.5)))
        let gapReadings = 4
        for k in 0..<gapReadings {
            lines.append(.measurement(MeasurementRecord(t: 1005 + Double(k) * 0.1, source: .ranging, beacon: "B1", rssi: -70)))
        }
        let result = try fit([DeviceOffsetInput(name: "r", lines: refLines), DeviceOffsetInput(name: "p", lines: lines)])
        XCTAssertEqual(result.skipped.noTruth, gapReadings)
        let produced = try XCTUnwrap(entry(result, "P"))
        XCTAssertEqual(produced.pairs, expectedPairs)
        XCTAssertEqual(produced.beacons, beaconCount)
        XCTAssertEqual(produced.cells, cells)
        XCTAssertEqual(produced.offsetDb, Double(offset))
        XCTAssertTrue(result.rejections.isEmpty)
        XCTAssertEqual(result.producedEntries, 1)
    }

    func testInterpolationWithinTwoSecondsIsUsed() throws {
        // Continuous-looking truth: records 1 s apart, a reading between them is interpolated.
        let locator = DeviceOffsetTruth(records: [
            TruthRecord(t: 10, x: 0, y: 0), TruthRecord(t: 11, x: 1, y: 0), TruthRecord(t: 14, x: 4, y: 0),
        ])
        XCTAssertEqual(locator.position(at: 10.5)?.x ?? -1, 0.5, accuracy: 1e-12)
        XCTAssertNil(locator.position(at: 12.5))     // 11 -> 14 is a 3 s gap
        XCTAssertNil(locator.position(at: 9.9))      // before the first record
        XCTAssertNil(locator.position(at: 14.1))     // after the last
        let exactlyTwo = DeviceOffsetTruth(records: [TruthRecord(t: 0, x: 0, y: 0), TruthRecord(t: 2, x: 2, y: 0)])
        XCTAssertEqual(exactlyTwo.position(at: 1)?.x ?? -1, 1, accuracy: 1e-12)   // 2.0 s is allowed
        let holdThenMove = DeviceOffsetTruth(records: [
            TruthRecord(t: 0, x: 1, y: 1), TruthRecord(t: 10, x: 1, y: 1), TruthRecord(t: 12, x: 3, y: 1),
        ])
        XCTAssertEqual(holdThenMove.position(at: 5)?.x ?? -1, 1, accuracy: 1e-12)    // inside the hold
        XCTAssertEqual(holdThenMove.position(at: 11)?.x ?? -1, 2, accuracy: 1e-12)  // 10 -> 12 within 2 s
    }

    func testInvalidRSSIIsSkippedAndCounted() throws {
        let reference = input(receiver: "R")
        let other = input(receiver: "P", value: { b, c, s in
            if b == "B1", c == 0 { return [0, 127, -111, -19, -110][s] }  // 0, 127, -111, -19 invalid; -110 valid
            return -60 - 3 * c - (Int(b.dropFirst()) ?? 0)
        })
        let result = try fit([reference, other])
        XCTAssertEqual(result.skipped.invalidRSSI, 4)
    }

    func testKeysWithFewerThanThreeSamplesAreDropped() throws {
        let reference = input(receiver: "R")
        // B2 on cell 3 has only 2 readings for P: that key is dropped, 39 pairs remain.
        let other = input(receiver: "P", value: { b, c, s in
            if b == "B2", c == 3, s >= 2 { return nil }
            return -60 - 3 * c - (Int(b.dropFirst()) ?? 0) - 8
        })
        let result = try fit([reference, other])
        let p = try XCTUnwrap(entry(result, "P"))
        XCTAssertEqual(p.pairs, 39)
        XCTAssertEqual(p.offsetDb, -8.0)
        XCTAssertEqual(result.skipped.sparseKeys, 1)
    }

    func testReferenceOnlyInputGivesOnlyTheReferenceEntry() throws {
        let result = try fit([input(receiver: "R")])
        XCTAssertEqual(result.table.entries.map(\.receiver), ["R"])
        XCTAssertEqual(result.producedEntries, 0)
        XCTAssertTrue(result.rejections.isEmpty)
    }

    func testImplausibleOffsetIsRejected() throws {
        let reference = input(receiver: "R", value: { _, c, _ in -50 - c })
        let other = input(receiver: "P", value: { _, c, _ in -50 - c - 35 })
        let result = try fit([reference, other])
        XCTAssertNil(entry(result, "P"))
        XCTAssertEqual(result.rejections, [.init(receiver: "P", source: .ranging, reason: .implausible)])
    }

    func testRecordingsOfOneReceiverArePooled() throws {
        let reference = input(receiver: "R")
        let firstHalf = input(name: "p1", receiver: "P", cells: Array(0..<5), value: { b, c, _ in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) - 8 })
        let secondHalf = input(name: "p2", receiver: "P", cells: Array(5..<10), value: { b, c, _ in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) - 8 })
        let p = try XCTUnwrap(entry(try fit([reference, firstHalf, secondHalf]), "P"))
        XCTAssertEqual(p.cells, 10)
        XCTAssertEqual(p.offsetDb, -8.0)
    }

    func testReceiverFallsBackToDeviceModel() throws {
        let reference = input(receiver: nil, deviceModel: "R", origin: .simulated)
        let other = input(receiver: "P", value: { b, c, _ in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) - 8 })
        XCTAssertEqual(reference.receiver, "R")
        XCTAssertEqual(try entry(fit([reference, other]), "P")?.offsetDb, -8.0)
    }

    func testOrderIndependence() throws {
        func inputs() -> [DeviceOffsetInput] {
            [
                input(receiver: "R", value: { b, c, s in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) + (s % 2) }),
                input(receiver: "P", value: { b, c, s in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) - 8 + (s % 3) }),
                input(receiver: "Q", value: { b, c, s in -60 - 3 * c - (Int(b.dropFirst()) ?? 0) + 5 - (s % 2) }),
            ]
        }
        let straight = try fit(inputs()).table.encoded()
        var rng = SplitMix64(seed: 99)
        for _ in 0..<5 {
            var shuffled = inputs().map { DeviceOffsetInput(name: $0.name, lines: $0.lines.shuffled(using: &rng)) }
            shuffled.shuffle(using: &rng)
            XCTAssertEqual(try fit(shuffled).table.encoded(), straight)
        }
        let reversed = inputs().reversed().map { DeviceOffsetInput(name: $0.name, lines: $0.lines.reversed()) }
        XCTAssertEqual(try fit(reversed).table.encoded(), straight)
    }

    func testRecoveryOverSeededNoise() throws {
        var failures: [String] = []
        for seed in 1...20 {
            var rng = SplitMix64(seed: UInt64(seed) &* 7919)
            let trueOffset = Double(seed - 1) * 30.0 / 19.0 - 15.0   // spans -15 ... +15
            let beacons = ["B1", "B2", "B3", "B4"]
            func level(_ beacon: String, _ cell: Int) -> Double { -45 - Double(cell) - 2 * Double(Int(beacon.dropFirst()) ?? 0) }
            let manyCells = Array(0..<60)   // 60 cells x 4 beacons = 240 shared keys, 5 readings each
            let reference = input(receiver: "R", cells: manyCells, beacons: beacons, samples: 5, value: { b, c, _ in
                Int((level(b, c % 30) + rng.nextGaussian(sigma: 3)).rounded())
            })
            let other = input(receiver: "P", cells: manyCells, beacons: beacons, samples: 5, value: { b, c, _ in
                Int((level(b, c % 30) + trueOffset + rng.nextGaussian(sigma: 3)).rounded())
            })
            let result = try fit([reference, other])
            guard let p = entry(result, "P") else { failures.append("seed \(seed): no entry"); continue }
            XCTAssertGreaterThanOrEqual(p.pairs, 200)
            if abs(p.offsetDb - trueOffset) > 1.0 { failures.append("seed \(seed): true \(trueOffset) estimated \(p.offsetDb)") }
        }
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "; "))
    }

    // MARK: Provenance

    private func twoWith(_ a: RecordingOrigin?, _ b: RecordingOrigin?, schemaA: String = "indooro-recording/3") -> [DeviceOffsetInput] {
        [input(name: "a.jsonl", receiver: "R", origin: a, schema: schemaA), input(name: "b.jsonl", receiver: "P", origin: b)]
    }

    func testMixedOriginsFail() {
        XCTAssertThrowsError(try fit(twoWith(.simulated, .external))) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .mixedOrigins([.external, .simulated]))
            XCTAssertTrue("\(error)".contains("mixedOrigins"))
        }
    }

    func testLegacyRecordingFailsWithUnknownOrigin() {
        let inputs = twoWith(nil, .simulated, schemaA: "indooro-recording/2")
        XCTAssertThrowsError(try fit(inputs)) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .unknownOrigin(name: "a.jsonl"))
            XCTAssertTrue("\(error)".contains("unknownOrigin"))
        }
        // A /3 session without origin is unknown as well.
        XCTAssertThrowsError(try fit(twoWith(nil, .simulated))) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .unknownOrigin(name: "a.jsonl"))
        }
    }

    func testNoSessionFails() {
        let noSession = input(name: "x.jsonl", receiver: "R", session: false)
        XCTAssertThrowsError(try fit([noSession, input(receiver: "P")])) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .noSession(name: "x.jsonl"))
        }
        let noReceiver = input(name: "y.jsonl", receiver: nil, deviceModel: nil)
        XCTAssertThrowsError(try fit([noReceiver, input(receiver: "P")])) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .noSession(name: "y.jsonl"))
        }
    }

    func testReferenceMissingFails() {
        XCTAssertThrowsError(try fit([input(receiver: "P"), input(receiver: "Q")])) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetFitError, .referenceMissing("R"))
        }
        XCTAssertThrowsError(try fit([], reference: "R"))
    }

    func testSimulatedStaysSimulatedAndExternalStaysExternal() throws {
        XCTAssertEqual(try fit(twoWith(.simulated, .simulated)).table.origin, .simulated)
        XCTAssertEqual(try fit(twoWith(.external, .external)).table.origin, .external)
        XCTAssertEqual(try fit(twoWith(.measured, .measured)).table.origin, .measured)
    }

    func testNoApiParameterDeclaresAnOrigin() {
        // The input carries only a name and the recording lines; the origin is always resolved from the session.
        let labels = Mirror(reflecting: input(receiver: "R")).children.compactMap(\.label)
        XCTAssertEqual(labels.sorted(), ["lines", "name"])
        // The only fit entry point takes inputs, a reference and limits.
        let result: (([DeviceOffsetInput], String, DeviceRSSIOffsetEstimator.Limits) throws -> DeviceOffsetFit) = DeviceRSSIOffsetEstimator.fit
        XCTAssertNotNil(result)
    }
}
