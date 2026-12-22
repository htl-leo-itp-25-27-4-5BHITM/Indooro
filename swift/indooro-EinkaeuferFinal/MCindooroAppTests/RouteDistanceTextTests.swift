import XCTest
@testable import MCindooroApp

@MainActor
final class RouteDistanceTextTests: XCTestCase {
    func testWordingFollowsTheRouteStart() {
        XCTAssertEqual(RouteDistanceText.make(meters: 13.6, origin: .position, isSimulated: false), "noch ca. 14 m")
        XCTAssertEqual(RouteDistanceText.make(meters: 14, origin: .entrance, isSimulated: false), "ab Eingang ca. 14 m")
        XCTAssertEqual(RouteDistanceText.make(meters: 9, origin: .lastStop("Obst"), isSimulated: false), "ab Obst ca. 9 m")
        XCTAssertEqual(RouteDistanceText.make(meters: 9, origin: .position, isSimulated: true), "ca. 9 m (simuliert)")
        XCTAssertEqual(RouteDistanceText.make(meters: 0.4, origin: .position, isSimulated: false), "noch unter 1 m")
    }
}
