import XCTest
@testable import IndooroNavigation
@testable import IndooroReplay

/// `IndooroNavigation` cannot use `TruthTrack` (it lives in `IndooroReplay`), so the offset estimator has its own
/// 40-line truth locator (`DeviceOffsetTruth`). It must agree with `TruthTrack` on holds and on interpolation
/// within the gap limit; it differs deliberately only where the gap exceeds 2.0 s (no truth instead of a line).
final class DeviceOffsetTruthAgreementTests: XCTestCase {
    private func records(_ list: [(Double, Float, Float)], kind: TruthKind? = nil) -> [TruthRecord] {
        list.map { TruthRecord(t: $0.0, x: $0.1, y: $0.2, kind: kind) }
    }

    private func assertSame(_ truth: [TruthRecord], times: [Double], file: StaticString = #filePath, line: UInt = #line) {
        let reference = TruthTrack(records: truth)
        let mine = DeviceOffsetTruth(records: truth)
        for t in times {
            let a = reference.position(at: t)
            let b = mine.position(at: t)
            XCTAssertEqual(a == nil, b == nil, "t=\(t)", file: file, line: line)
            if let a, let b {
                XCTAssertEqual(a.x, b.x, accuracy: 1e-9, "t=\(t)", file: file, line: line)
                XCTAssertEqual(a.y, b.y, accuracy: 1e-9, "t=\(t)", file: file, line: line)
            }
        }
    }

    func testHoldCasesAgree() {
        let truth = records([(10, 3, 4), (20, 3, 4), (30, 3, 4), (40, 7, 4), (41, 8, 4), (50, 8, 4)])
        assertSame(truth, times: [5, 10, 12.5, 20, 29.99, 30, 40, 40.5, 41, 45, 50, 51])
    }

    func testInterpolationWithinTheGapAgrees() {
        let truth = records([(0, 0, 0), (1.5, 3, 0), (3, 3, 3)])
        assertSame(truth, times: [-1, 0, 0.75, 1.5, 2.25, 3, 4])
    }

    func testContinuousTrackAgrees() {
        let truth = records([(0, 0, 0), (1, 1, 0), (2, 2, 1)], kind: .continuous)
        assertSame(truth, times: [-0.5, 0, 0.5, 1, 1.5, 2, 2.5])
    }

    func testGapAboveTwoSecondsIsTheDeliberateDifference() {
        let truth = records([(0, 0, 0), (10, 10, 0)])
        XCTAssertNotNil(TruthTrack(records: truth).position(at: 5))
        XCTAssertNil(DeviceOffsetTruth(records: truth).position(at: 5))
    }
}
