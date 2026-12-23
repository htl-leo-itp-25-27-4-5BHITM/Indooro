import CoreGraphics
import IndooroModels
import IndooroPersistence
import XCTest
@testable import MCindooroApp

/// The intents of `AppModel` with the real stores behind them; only the API client is a double.
@MainActor
final class AppModelTests: XCTestCase {
    private var client: FakeAPIClient!
    fileprivate var model: AppModel!

    fileprivate let bread = Product(id: 1, name: "Brot", price: 1, layoutCode: "310/1")
    fileprivate let milk = Product(id: 2, name: "Milch", price: 1, layoutCode: "320/1")
    fileprivate let water = Product(id: 3, name: "Wasser", price: 1, layoutCode: "330/1")
    private let unknown = Product(id: 4, name: "Kerze", price: 1, layoutCode: "999/9")

    override func setUp() async throws {
        client = FakeAPIClient()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeA)] = .success(StoreFixtures.layout(["310/1", "320/1", "330/1"]))
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeB)] = .success(StoreFixtures.layout(["320/1"]))
        var dependencies = AppDependencies.preview
        dependencies.apiClient = client
        model = AppModel(dependencies: dependencies)
        await model.selectStore(StoreFixtures.storeA).value
    }

    fileprivate var tour: ShoppingSessionManager { model.sessionManager }

    fileprivate func startTour(_ products: [Product]) throws {
        products.forEach { model.add(product: $0) }
        model.startTour(listID: try XCTUnwrap(model.listManager.selectedList?.id))
    }

    // MARK: Store

    func testSelectionClosesThePickerOnlyOnSuccess() async {
        XCTAssertFalse(model.router.isStorePickerPresented)
        model.openStorePicker()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeB)] = .failure(.offline)
        await model.selectStore(StoreFixtures.storeB).value
        XCTAssertTrue(model.router.isStorePickerPresented)
        XCTAssertEqual(model.storeContext.activeStore?.id, StoreFixtures.storeA.id)
        XCTAssertNotNil(model.storeContext.selectionErrorMessage)
    }

    func testSearchesFollowTheActiveStore() async {
        XCTAssertEqual(model.mapSearch.activeStoreCode, "A-1")
        await model.selectStore(StoreFixtures.storeB).value
        XCTAssertEqual(model.mapSearch.activeStoreCode, "B-1")
        XCTAssertEqual(model.planningSearch.activeStoreCode, "B-1")
    }

    // MARK: Single product

    func testProductTargetRouteAndClear() {
        model.show(product: milk)
        XCTAssertEqual(model.router.selectedSection, .map)
        XCTAssertEqual(model.navigationSession.targetPosition, CGPoint(x: 9, y: 4.5))
        XCTAssertFalse(model.router.targetGuidance.isActive(for: milk))
        model.startRoute(to: milk)
        XCTAssertTrue(model.router.targetGuidance.isActive(for: milk))
        XCTAssertGreaterThan(model.navigationSession.remainingRoute.pointCount, 1)
        model.clearTarget()
        XCTAssertNil(model.navigationSession.targetPosition)
        XCTAssertFalse(model.router.targetGuidance.isActive(for: milk))
    }

    func testAnotherStoreDropsTheTargetAndReloadKeepsIt() async {
        model.show(product: milk)
        await model.selectStore(StoreFixtures.storeA).value
        XCTAssertEqual(model.router.targetProduct, milk)
        XCTAssertNotNil(model.navigationSession.targetPosition)
        await model.selectStore(StoreFixtures.storeB).value
        XCTAssertNil(model.router.targetProduct)
        XCTAssertNil(model.navigationSession.targetPosition)
    }

    // MARK: Tour

    func testTourFromStartToFinish() throws {
        try startTour([bread, milk, water, unknown])
        XCTAssertEqual(tour.snapshot?.tourProgress?.text, "Stopp 1 von 3")
        XCTAssertEqual(model.navigationSession.laterLegs.count, 2)

        model.completeCurrentStop()
        XCTAssertEqual(tour.snapshot?.tourProgress, TourProgress(stopNumber: 2, stopCount: 3))
        XCTAssertEqual(model.navigationSession.laterLegs.count, 1)
        model.skipCurrentStop()
        model.completeCurrentStop()

        let snapshot = try XCTUnwrap(tour.snapshot)
        XCTAssertTrue(snapshot.isFinished)
        XCTAssertNil(snapshot.tourProgress)
        XCTAssertEqual(snapshot.tourSummary, TourSummary(found: 2, notFound: 0, skipped: 1, withoutShelf: 1))
        XCTAssertTrue(tour.isActive)
        model.stopTour()
        XCTAssertFalse(tour.isActive)
        XCTAssertNil(tour.snapshot)
    }

    func testUndoBringsTheLastStopBack() throws {
        try startTour([bread, milk])
        let first = try XCTUnwrap(tour.snapshot?.currentStop)
        model.completeCurrentStop()
        XCTAssertEqual(tour.lastLeftStop?.title, first.title)
        model.undoLastStopCompletion()
        XCTAssertEqual(tour.snapshot?.currentStop?.id, first.id)
        XCTAssertEqual(model.navigationSession.activeStopID, first.id)
        XCTAssertEqual(tour.snapshot?.tourProgress, TourProgress(stopNumber: 1, stopCount: 2))
        XCTAssertNil(tour.lastLeftStop)
        model.undoLastStopCompletion()
        XCTAssertEqual(tour.snapshot?.currentStop?.id, first.id)
    }

    func testUndoRestoresTheOrderAndTheRouteOrigin() throws {
        try startTour([bread, milk, water])
        for completions in 0...1 {
            for _ in 0..<completions { model.completeCurrentStop() }
            let order = tour.snapshot?.orderedStops.map(\.id)
            let origin = model.navigationSession.routeOriginKind
            let route = model.navigationSession.remainingRoute
            model.completeCurrentStop()
            model.undoLastStopCompletion()
            XCTAssertEqual(tour.snapshot?.orderedStops.map(\.id), order)
            XCTAssertEqual(model.navigationSession.plan.map(\.id), order)
            XCTAssertEqual(model.navigationSession.routeOriginKind, origin)
            XCTAssertEqual(model.navigationSession.remainingRoute, route)
        }
        XCTAssertNotEqual(model.navigationSession.routeOriginKind, .entrance)
    }

    func testUndoAfterTheLastStopResumesTheTour() throws {
        try startTour([bread])
        model.skipCurrentStop()
        XCTAssertEqual(tour.snapshot?.isFinished, true)
        model.undoLastStopCompletion()
        XCTAssertEqual(tour.snapshot?.isFinished, false)
        XCTAssertEqual(model.navigationSession.mode, .tour)
        XCTAssertEqual(model.listManager.selectedList?.openItemCount, 1)
    }

    func testListChangesReachTheTour() throws {
        try startTour([bread, milk])
        model.add(product: water)
        XCTAssertEqual(tour.snapshot?.totalStopCount, 3)
        let milkItem = try XCTUnwrap(model.listManager.selectedList?.items.first { $0.productID == 2 })
        model.markItemNotFound(milkItem)
        XCTAssertEqual(tour.snapshot?.orderedStops.count, 2)
        XCTAssertEqual(tour.snapshot?.tourSummary.notFound, 1)
        XCTAssertEqual(tour.snapshot?.tourSummary.skipped, 0)
        model.toggleItem(try XCTUnwrap(model.listManager.selectedList?.items.first { $0.productID == 2 }))
        XCTAssertEqual(tour.snapshot?.orderedStops.count, 3)
    }

    func testNotFoundOnTheLastItemLeavesTheStopAndCanBeUndone() throws {
        try startTour([bread])
        let item = try XCTUnwrap(tour.snapshot?.currentStop?.items.first)
        model.markItemNotFound(item)
        XCTAssertEqual(model.listManager.selectedList?.items.first?.status, .missing)
        XCTAssertEqual(tour.snapshot?.isFinished, true)
        XCTAssertEqual(tour.snapshot?.tourSummary, TourSummary(found: 0, notFound: 1, skipped: 0, withoutShelf: 0))
        model.undoLastStopCompletion()
        XCTAssertEqual(tour.snapshot?.currentStop?.items.map(\.id), [item.id])
    }

    /// Bread is ticked on an earlier tour that was ended; milk and water are new on the same list.
    private func startSecondTour() throws {
        try startTour([bread])
        model.completeCurrentStop()
        model.stopTour()
        try startTour([milk, water])
    }

    func testASecondTourOnTheSameListCountsOnlyWhatWasOpenAtItsStart() throws {
        try startSecondTour()
        XCTAssertEqual(tour.snapshot?.tourProgress?.text, "Stopp 1 von 2")
        XCTAssertEqual(tour.snapshot?.completedItems, [])
        model.completeCurrentStop()
        model.completeCurrentStop()
        XCTAssertEqual(tour.snapshot?.tourSummary, TourSummary(found: 2, notFound: 0, skipped: 0, withoutShelf: 0))
    }

    func testReopeningAnEarlierItemBringsItIntoTheTour() throws {
        try startSecondTour()
        let earlier = { try XCTUnwrap(self.model.listManager.selectedList?.items.first { $0.productID == 1 }) }
        model.toggleItem(try earlier())
        XCTAssertEqual(tour.snapshot?.totalStopCount, 3)
        model.toggleItem(try earlier())
        XCTAssertEqual(tour.snapshot?.tourSummary.found, 1)
    }

    func testARestartKeepsTheScopeOfTheTour() async throws {
        let suite = "tour-restart-\(UUID().uuidString)"
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        func launch() async -> AppModel {
            var dependencies = AppDependencies.preview
            dependencies.apiClient = client
            dependencies.defaults = UserDefaults(suiteName: suite)!
            dependencies.shoppingRepository = ShoppingListRepository(directory: directory, defaults: dependencies.defaults)
            let launched = AppModel(dependencies: dependencies)
            await launched.selectStore(StoreFixtures.storeA).value
            return launched
        }
        model = await launch()
        try startSecondTour()
        model.completeCurrentStop()
        await model.saveNow()

        model = await launch()
        XCTAssertEqual(tour.snapshot?.tourProgress?.text, "Stopp 2 von 2")
        XCTAssertEqual(tour.snapshot?.tourSummary.found, 1)
    }

    func testARestartMidTourKeepsTheRouteOrigin() async throws {
        let suite = "tour-origin-\(UUID().uuidString)"
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        func launch() async -> AppModel {
            var dependencies = AppDependencies.preview
            dependencies.apiClient = client
            dependencies.defaults = UserDefaults(suiteName: suite)!
            dependencies.shoppingRepository = ShoppingListRepository(directory: directory, defaults: dependencies.defaults)
            let launched = AppModel(dependencies: dependencies)
            await launched.selectStore(StoreFixtures.storeA).value
            return launched
        }
        model = await launch()
        try startTour([bread, milk, water])
        model.completeCurrentStop()
        let origin = model.navigationSession.routeOriginKind
        let order = tour.snapshot?.orderedStops.map(\.id)
        XCTAssertNotEqual(origin, .entrance)
        await model.saveNow()

        model = await launch()
        XCTAssertEqual(model.navigationSession.routeOriginKind, origin)
        XCTAssertEqual(tour.snapshot?.orderedStops.map(\.id), order)
    }

    func testAnotherStoreEndsTheTourAndKeepsTheList() async throws {
        try startTour([bread, milk, water])
        model.beaconManager.setManualUserPosition(CGPoint(x: 10, y: 10))
        model.skipCurrentStop()
        client.answers["/products/by-ids"] = .success(ListRefreshAnswer.json([milk]))
        await model.selectStore(StoreFixtures.storeB).value

        XCTAssertFalse(tour.isActive)
        XCTAssertNil(tour.snapshot)
        XCTAssertNil(tour.lastLeftStop)
        XCTAssertNil(model.beaconManager.position)
        XCTAssertEqual(model.navigationSession.mode, .idle)
        XCTAssertEqual(model.listManager.selectedList?.openItemCount, 2)
    }

    func testAPositionSetByTheShopperEndsWithTheNextFinishedStop() throws {
        try startTour([bread, milk, water])
        model.beaconManager.setManualUserPosition(CGPoint(x: 10, y: 10))
        let set = model.beaconManager.position
        XCTAssertEqual(model.navigationSession.routeOriginKind, .position)

        model.completeCurrentStop()
        XCTAssertNil(model.beaconManager.position)
        guard case .lastStop = model.navigationSession.routeOriginKind else { return XCTFail("Route beginnt nicht am letzten Stopp") }

        model.undoLastStopCompletion()
        XCTAssertEqual(model.beaconManager.position, set)
        XCTAssertEqual(model.navigationSession.routeOriginKind, .position)

        // A skipped stop says nothing about where the shopper is.
        model.skipCurrentStop()
        XCTAssertEqual(model.beaconManager.position, set)
    }

    func testFailedSelectionDuringATourChangesNothing() async throws {
        try startTour([bread, milk])
        let before = tour.snapshot?.orderedStops.map(\.id)
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeB)] = .failure(.offline)
        await model.selectStore(StoreFixtures.storeB).value
        XCTAssertEqual(tour.snapshot?.orderedStops.map(\.id), before)
        XCTAssertEqual(model.storeContext.floor.elements.count, 4)
    }

    func testTourWithoutStoreOpensTheOnlyReleasedStore() async throws {
        let fresh = AppModel(dependencies: {
            var dependencies = AppDependencies.preview
            dependencies.apiClient = client
            return dependencies
        }())
        client.answers["/mobile/stores"] = .success(Data("""
        [{"id": "\(StoreFixtures.storeA.id.uuidString)", "storeCode": "A-1", "name": "Markt A", "city": "Linz"}]
        """.utf8))
        fresh.add(product: bread)
        fresh.startTour(listID: try XCTUnwrap(fresh.listManager.selectedList?.id))
        XCTAssertTrue(fresh.router.isStorePickerPresented)
        fresh.mapAppeared()
        let opened = await eventually { !fresh.router.isStorePickerPresented }
        XCTAssertTrue(opened)
        XCTAssertEqual(fresh.storeContext.activeStore?.storeCode, "A-1")
        XCTAssertEqual(fresh.sessionManager.snapshot?.orderedStops.count, 1)
    }
}
extension AppModelTests {
    /// A double tap: the second call still names the stop the button was drawn for and must do nothing.
    func testAnActionForAStopThatIsNoLongerCurrentIsIgnored() throws {
        try startTour([bread, milk, water])
        let first = try XCTUnwrap(tour.snapshot?.currentStop?.id)
        model.completeCurrentStop(ifStill: first)
        model.completeCurrentStop(ifStill: first)
        model.skipCurrentStop(ifStill: first)
        model.confirmArrival(ifStill: first)
        XCTAssertEqual(tour.snapshot?.tourProgress, TourProgress(stopNumber: 2, stopCount: 3))
    }

    func testTheUndoOfferExpiresInItsOwner() async throws {
        tour.undoLifetime = .milliseconds(20)
        try startTour([bread, milk])
        model.completeCurrentStop()
        XCTAssertNotNil(tour.lastLeftStop)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNil(tour.lastLeftStop)
    }
}
