import CoreGraphics
import IndooroModels
import XCTest
@testable import MCindooroApp

/// The DEBUG walk, driven by its step function; no test waits for the timer.
@MainActor
final class SimulatedWalkTests: XCTestCase {
    private var model: AppModel!

    override func setUp() async throws {
        let client = FakeAPIClient()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeA)] = .success(StoreFixtures.layout(["310/1", "320/1", "330/1"]))
        var dependencies = AppDependencies.preview
        dependencies.apiClient = client
        let study = StudySessionStore(
            root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), enabled: true
        )
        model = AppModel(dependencies: dependencies, studyStore: study)
        await model.selectStore(StoreFixtures.storeA).value
        for (id, code) in ["310/1", "330/1"].enumerated() {
            model.add(product: Product(id: id + 1, name: "Produkt \(id)", price: 1, layoutCode: code))
        }
        model.startTour(listID: try XCTUnwrap(model.listManager.selectedList?.id))
        model.setTrackingMode(.simulated)
        // The timer would add steps of its own.
        model.simulatedWalk.stop()
    }

    override func tearDown() async throws {
        model.setTrackingMode(.debugNoBeacons)
        NavigationRecorder.shared.stop()
    }

    private func walk(seconds: Double) {
        for _ in 0..<Int(seconds / 0.25) { model.simulatedWalk.step(by: 0.25) }
    }

    func testPointOnRoute() {
        let route = [CGPoint(x: 0, y: 0), CGPoint(x: 3, y: 0), CGPoint(x: 3, y: 4)]
        XCTAssertEqual(SimulatedWalk.point(on: route, after: 1), CGPoint(x: 1, y: 0))
        XCTAssertEqual(SimulatedWalk.point(on: route, after: 5), CGPoint(x: 3, y: 2))
        XCTAssertEqual(SimulatedWalk.point(on: route, after: 99), CGPoint(x: 3, y: 4))
        XCTAssertNil(SimulatedWalk.point(on: [], after: 1))
    }

    func testWalksToTheStopWaitsAndGoesOn() throws {
        walk(seconds: 1)
        let start = try XCTUnwrap(model.beaconManager.position)
        XCTAssertEqual(start.source, .simulated)
        XCTAssertTrue(start.isTrusted)
        walk(seconds: 2)
        let later = try XCTUnwrap(model.beaconManager.position)
        XCTAssertLessThanOrEqual(hypot(later.point.x - start.point.x, later.point.y - start.point.y), 2 * SimulatedWalk.speed + 0.01)
        XCTAssertNotEqual(later.point, start.point)

        let firstStop = model.navigationSession.activeStopID
        walk(seconds: 60)
        let atStop = model.beaconManager.position?.point
        walk(seconds: 10)
        XCTAssertEqual(model.beaconManager.position?.point, atStop, "Stands still until the stop is completed")
        XCTAssertEqual(model.navigationSession.activeStopID, firstStop)
        XCTAssertEqual(model.navigationSession.arrivalSuggestion?.stopID, firstStop)

        model.confirmArrival()
        XCTAssertNotEqual(model.navigationSession.activeStopID, firstStop)
        walk(seconds: 60)
        XCTAssertNotEqual(model.beaconManager.position?.point, atStop)
        XCTAssertEqual(model.navigationSession.arrivalSuggestion?.stopID, model.navigationSession.activeStopID)
    }

    func testLeavingTheModeRemovesThePositionAtOnce() {
        walk(seconds: 5)
        XCTAssertEqual(model.navigationSession.routeOriginKind, .position)
        model.setTrackingMode(.debugNoBeacons)
        XCTAssertNil(model.beaconManager.position)
        XCTAssertEqual(model.navigationSession.routeOriginKind, .entrance)
        walk(seconds: 1)
        XCTAssertNil(model.beaconManager.position)
    }

    func testRecordingAndSimulationExcludeEachOther() {
        NavigationRecorder.shared.start()
        XCTAssertFalse(NavigationRecorder.shared.isActive)

        model.setTrackingMode(.debugNoBeacons)
        NavigationRecorder.shared.start()
        XCTAssertTrue(NavigationRecorder.shared.isActive)
        model.setTrackingMode(.simulated)
        XCTAssertEqual(model.beaconManager.trackingMode, .debugNoBeacons)
    }

    func testStudyTaskEndsAndRefusesTheSimulation() throws {
        walk(seconds: 1)
        let task = StudyTask(no: 1, productId: 1, productName: "Produkt 0", layoutCode: "310/1")
        try model.studyStore.createSession(testId: "T07", storeCode: "A-1", tasks: [task])
        try model.startStudyTask(no: 1)
        XCTAssertEqual(model.beaconManager.trackingMode, .debugNoBeacons)
        XCTAssertNil(model.beaconManager.position)
        XCTAssertEqual(model.router.targetProduct?.id, 1)
        model.setTrackingMode(.simulated)
        XCTAssertEqual(model.beaconManager.trackingMode, .debugNoBeacons)
    }
}
