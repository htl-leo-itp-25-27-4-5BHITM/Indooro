import CoreGraphics
import IndooroNavigation
import IndooroPositioning
import XCTest
@testable import MCindooroApp

/// One published position: source and trust follow the last accepted event.
@MainActor
final class ShopperPositionTests: XCTestCase {
    private var client: FakeAPIClient!
    private var context: StoreContext!
    private var beacons: BeaconManager!

    override func setUp() async throws {
        client = FakeAPIClient()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeA)] = .success(StoreFixtures.layout(["310/1"]))
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeB)] = .success(StoreFixtures.layout(["320/1"]))
        context = StoreContext(client: client, cache: StoreFixtures.temporaryCache(), defaults: StoreFixtures.temporaryDefaults())
        beacons = BeaconManager(storeContext: context, dependencies: .preview)
        await context.select(StoreFixtures.storeA).value
    }

    private func tick(_ point: SIMD2<Float>?, confidence: Float, display: PositionDisplay? = nil) {
        beacons.publish(PositionEstimate(t: Date().timeIntervalSince1970, strategy: .trilateration, point: point, confidence: confidence, display: display))
    }

    func testTapAndQRCodeAreTrustedAndKeepTheirSource() {
        XCTAssertNil(beacons.position)
        beacons.setManualUserPosition(CGPoint(x: 10, y: 10))
        XCTAssertEqual(beacons.position?.source, .manual)
        XCTAssertTrue(beacons.isPositionTrusted)
        beacons.setManualUserPosition(CGPoint(x: 12, y: 10), source: .anchor)
        XCTAssertEqual(beacons.position?.source, .anchor)
        XCTAssertEqual(beacons.userPosition, beacons.position?.point)
    }

    func testManualPositionHoldsUntilATrustedTick() {
        beacons.setManualUserPosition(CGPoint(x: 10, y: 10))
        let manual = beacons.position
        tick(SIMD2(3, 10), confidence: 0)
        tick(nil, confidence: 0, display: .unknown)
        XCTAssertEqual(beacons.position, manual)
        tick(SIMD2(3, 10), confidence: 1)
        XCTAssertEqual(beacons.position, ShopperPosition(point: CGPoint(x: 3, y: 10), source: .beacon, isTrusted: true))
    }

    func testBeaconPositionAgesFromTrustedToUnknown() {
        tick(SIMD2(3, 10), confidence: 1)
        tick(nil, confidence: 0, display: .lastKnown(SIMD2(3, 10), ageSeconds: 5))
        XCTAssertEqual(beacons.position, ShopperPosition(point: CGPoint(x: 3, y: 10), source: .beacon, isTrusted: false))
        tick(nil, confidence: 0, display: .unknown)
        XCTAssertNil(beacons.position)
    }

    func testAnotherStoreForgetsThePosition() async {
        beacons.setManualUserPosition(CGPoint(x: 10, y: 10))
        await context.select(StoreFixtures.storeA).value
        XCTAssertNotNil(beacons.position, "Reloading the same store keeps the position")
        await context.select(StoreFixtures.storeB).value
        XCTAssertNil(beacons.position)
        tick(nil, confidence: 0, display: .lastKnown(SIMD2(3, 10), ageSeconds: 5))
        XCTAssertNil(beacons.position)
    }
}
