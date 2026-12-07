import XCTest
@testable import IndooroNavigation

final class GridBayesNumericsTests: XCTestCase {
    func testLogPhiMatchesTheVectorTable() throws {
        let vector = try GridBayesFixtures.loadVector("logphi-table")
        let table = try XCTUnwrap(vector["table"] as? [[String: Any]])
        XCTAssertGreaterThan(table.count, 40)
        var worst = 0.0
        for row in table {
            let x = try XCTUnwrap(row["x"] as? Double), want = try XCTUnwrap(row["logPhi"] as? Double)
            let got = GridBayesMath.logPhi(x)
            let relative = abs(got - want) / max(abs(want), 1e-300)
            worst = max(worst, relative)
            XCTAssertLessThanOrEqual(relative, 1e-9, "logPhi(\(x)) = \(got), scipy \(want)")
        }
        print("GRIDBAYES logPhi max relative difference \(worst)")
    }

    func testLogPhiIsMonotonicAndFiniteInTheTail() {
        var previous = -Double.infinity
        var x = -60.0
        while x <= 8 {
            let value = GridBayesMath.logPhi(x)
            XCTAssertTrue(value.isFinite)
            XCTAssertGreaterThan(value, previous, "not increasing at \(x)")
            previous = value
            x += 0.25
        }
        XCTAssertTrue(GridBayesMath.logPhi(-1e4).isFinite)
        XCTAssertEqual(GridBayesMath.logPhi(-1e4), -0.5 * 1e8 - log(1e4) - 0.5 * log(2 * Double.pi), accuracy: 1e-6)
        XCTAssertEqual(GridBayesMath.logPhi(8), 0, accuracy: 1e-14)
    }

    func testBothBranchesAgreeAtTheSwitch() {
        // The asymptotic series and erfc must not jump at the threshold (platform math differs in the last digits only).
        let x = GridBayesMath.asymptoticThreshold
        let below = GridBayesMath.logPhi(x - 1e-9), above = GridBayesMath.logPhi(x + 1e-9)
        XCTAssertEqual(below, above, accuracy: 1e-6 * abs(above) * 1e-3)
    }

    func testSpecSilentBeaconValues() {
        // mu = -70 and -100, offset 0, threshold -95, missSigma 6 (spec "Silent beacon penalises nearby cells")
        let near = GridBayesMath.logPhi((-95 + 70) / 6.0), far = GridBayesMath.logPhi((-95 + 100) / 6.0)
        XCTAssertEqual(near, -11.0776, accuracy: 1e-4)
        XCTAssertEqual(far, -0.2261, accuracy: 1e-4)
        XCTAssertEqual(exp(far - near), 5.2e4, accuracy: 5.2e4 * 0.01)
    }

    func testSubtractMaximum() {
        var values = [-3.0, -1.0, -2.0]
        XCTAssertEqual(GridBayesMath.subtractMaximum(&values), -1.0)
        XCTAssertEqual(values, [-2.0, 0.0, -1.0])
    }
}
