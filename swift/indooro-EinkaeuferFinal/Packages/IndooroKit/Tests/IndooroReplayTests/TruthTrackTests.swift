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
}
