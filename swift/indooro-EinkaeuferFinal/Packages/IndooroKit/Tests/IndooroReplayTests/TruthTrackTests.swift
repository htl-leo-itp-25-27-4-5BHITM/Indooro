import XCTest
@testable import IndooroNavigation
@testable import IndooroReplay

final class TruthTrackTests: XCTestCase {
    private func marker(_ t: Double, _ x: Double, _ y: Double) -> TruthTrack.Marker {
        TruthTrack.Marker(t: t, x: x, y: y, label: nil)
    }

    func testInterpolatesLinearlyBetweenDifferentMarkers() {
        let track = TruthTrack(markers: [marker(10, 0, 0), marker(20, 10, 4)])
        XCTAssertEqual(track.position(at: 15), SIMD2(5, 2))
        XCTAssertEqual(track.position(at: 10), SIMD2(0, 0))
        XCTAssertEqual(track.position(at: 20), SIMD2(10, 4))
    }

    func testNoTruthOutsideTheMarkerRange() {
        let track = TruthTrack(markers: [marker(10, 0, 0), marker(20, 10, 0)])
        XCTAssertNil(track.position(at: 9.99))
        XCTAssertNil(track.position(at: 20.01))
        XCTAssertNil(TruthTrack(markers: []).position(at: 1))
    }

    func testIdenticalConsecutiveMarkersFormAHold() {
        let track = TruthTrack(markers: [marker(0, 1, 1), marker(30, 1, 1), marker(40, 11, 1)])
        XCTAssertEqual(track.holds, [TruthTrack.Hold(start: 0, end: 30, x: 1, y: 1)])
        XCTAssertEqual(track.position(at: 12), SIMD2(1, 1))
        XCTAssertEqual(track.position(at: 35), SIMD2(6, 1))
    }

    func testUnsortedMarkersAreSortedStably() {
        let track = TruthTrack(markers: [marker(20, 10, 0), marker(10, 0, 0)])
        XCTAssertEqual(track.position(at: 15), SIMD2(5, 0))
    }

    func testNonFiniteMarkersAreIgnored() {
        let track = TruthTrack(markers: [marker(10, 0, 0), marker(.nan, 5, 5), marker(20, 10, 0)])
        XCTAssertEqual(track.markers.count, 2)
    }

    // MARK: kind continuous (indooro-recording/3)

    func testContinuousLinesInterpolateByPositionAndAreNoMarkers() {
        let track = TruthTrack(markers: [], continuous: [marker(0, 0, 0), marker(10, 10, 0), marker(20, 10, 10)])
        XCTAssertTrue(track.markers.isEmpty)
        XCTAssertFalse(track.isEmpty)
        XCTAssertEqual(track.position(at: 5), SIMD2(5, 0))
        XCTAssertEqual(track.position(at: 15), SIMD2(10, 5))
        XCTAssertEqual(track.position(at: 0), SIMD2(0, 0))
        XCTAssertEqual(track.position(at: 20), SIMD2(10, 10))
        XCTAssertNil(track.position(at: 20.5))
        XCTAssertNil(track.position(at: -1))
    }

    func testRecordsSplitByKindAndUnsortedContinuousIsSorted() throws {
        let records = [
            TruthRecord(t: 20, x: 10, y: 0, kind: .continuous),
            TruthRecord(t: 0, x: 0, y: 0, marker: "M1"),
            TruthRecord(t: 10, x: 0, y: 0, kind: .continuous),
            TruthRecord(t: 30, x: 4, y: 4, marker: "M2", kind: .marker),
        ]
        let track = TruthTrack(records: records)
        XCTAssertEqual(track.markers.map(\.label), ["M1", "M2"])
        XCTAssertEqual(track.continuous.map(\.t), [10, 20])
        XCTAssertEqual(track.position(at: 15), SIMD2(5, 0), "inside the continuous range the continuous lines decide")
        XCTAssertEqual(try XCTUnwrap(track.position(at: 25)).x, 10.0 / 3.0 * 1.0, accuracy: 1e-9, "outside it the marker rules apply (M1 to M2)")
    }

    // MARK: shared vectors (recording/schema/truth-at-time-vectors.json)

    /// Reads the shared truth-at-time vectors that the Positioning Lab and the Python conformance tests also run.
    /// `TruthTrack` implements only the marker mode `interpolate` (the Lab default for recordings); cases with
    /// `matching: hold-or-nearest` exercise a Lab-only option and are skipped here, counted explicitly.
    func testSharedTruthVectors() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // IndooroReplayTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // IndooroKit
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // indooro-EinkaeuferFinal
            .deletingLastPathComponent() // swift
            .deletingLastPathComponent() // repository root
            .appendingPathComponent("recording/schema/truth-at-time-vectors.json")
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        XCTAssertEqual(root["schema"] as? String, "indooro-truth-at-time-vectors/1")
        let tolerance = try XCTUnwrap(root["tolerance"] as? Double)
        let cases = try XCTUnwrap(root["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 12)

        func number(_ value: Any) -> Double { (value as? NSNumber)?.doubleValue ?? .nan }
        func samples(_ value: Any?) throws -> [Marker] {
            try XCTUnwrap(value as? [[Any]]).map { triple in
                Marker(t: number(triple[0]), x: number(triple[1]), y: number(triple[2]), label: nil)
            }
        }

        var checked = 0
        var skipped = 0
        for vector in cases {
            let id = vector["id"] as? String ?? "?"
            let matching = vector["matching"] as? String ?? "interpolate"
            guard matching == "interpolate" else {
                skipped += 1
                continue
            }
            let track = TruthTrack(markers: try samples(vector["markers"]), continuous: try samples(vector["track"]))
            for query in try XCTUnwrap(vector["queries"] as? [[Any]], id) {
                let t = number(query[0])
                let actual = track.position(at: t)
                if let expected = query[1] as? [Any] {
                    let position = try XCTUnwrap(actual, "\(id) t=\(t): expected a position, got nil")
                    XCTAssertEqual(position.x, number(expected[0]), accuracy: tolerance, "\(id) t=\(t) x")
                    XCTAssertEqual(position.y, number(expected[1]), accuracy: tolerance, "\(id) t=\(t) y")
                } else {
                    XCTAssertNil(actual, "\(id) t=\(t): expected no truth")
                }
                checked += 1
            }
        }
        XCTAssertEqual(skipped, cases.filter { ($0["matching"] as? String) == "hold-or-nearest" }.count)
        XCTAssertGreaterThan(checked, 30, "most vector queries must run in Swift")
    }

    private typealias Marker = TruthTrack.Marker
}
