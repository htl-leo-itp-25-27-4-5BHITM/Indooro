import IndooroModels
import IndooroNetworking
import IndooroPersistence
import XCTest
@testable import MCindooroApp

@MainActor
final class StoreContextTests: XCTestCase {
    private let a = StoreFixtures.storeA
    private let b = StoreFixtures.storeB
    private var client: FakeAPIClient!
    private var cache: LayoutCacheStore!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        client = FakeAPIClient()
        cache = StoreFixtures.temporaryCache()
        defaults = StoreFixtures.temporaryDefaults()
        client.answers[StoreFixtures.layoutPath(a)] = .success(StoreFixtures.layout(["310/1"], shop: "A"))
        client.answers[StoreFixtures.layoutPath(b)] = .success(StoreFixtures.layout(["320/1", "330/1"], shop: "B"))
    }

    private func makeContext() -> StoreContext {
        StoreContext(client: client, cache: cache, defaults: defaults)
    }

    func testStartsWithBundledPlanAndNoStore() {
        let context = makeContext()
        XCTAssertNil(context.activeStore)
        XCTAssertEqual(context.selection, .none)
        XCTAssertEqual(context.layoutSource, .bundle)
        XCTAssertFalse(context.floor.elements.isEmpty)
    }

    func testSelectionActivatesStoreFloorAndGraphTogether() async {
        let context = makeContext()
        let revision = context.layoutRevision
        let task = context.select(a)
        XCTAssertEqual(context.selection, .loading(a))
        await task.value
        XCTAssertEqual(context.selection, .ready)
        XCTAssertEqual(context.activeStoreCode, "A-1")
        XCTAssertEqual(context.floor.elements.count, 2)
        XCTAssertEqual(context.layoutRevision, revision + 1)
        XCTAssertEqual(context.layout?.graph.revision, context.layoutRevision)
        XCTAssertNotNil(context.navigationGraph)
        XCTAssertNil(context.layoutNotice)
    }

    func testFailedSelectionKeepsPreviousStoreAndShowsError() async {
        let context = makeContext()
        await context.select(a).value
        let revision = context.layoutRevision
        client.answers[StoreFixtures.layoutPath(b)] = .failure(.http(status: 500, message: nil))
        await context.select(b).value
        XCTAssertEqual(context.activeStore, a)
        XCTAssertEqual(context.layoutRevision, revision)
        XCTAssertEqual(context.selection, .failed(b, message: "Der Server meldet einen Fehler (HTTP 500)."))
        XCTAssertNotNil(context.selectionErrorMessage)
    }

    func testUnreadablePlanIsAFailure() async {
        client.answers[StoreFixtures.layoutPath(a)] = .success(Data("{}".utf8))
        let context = makeContext()
        await context.select(a).value
        XCTAssertNil(context.activeStore)
        XCTAssertEqual(context.selection, .failed(a, message: "Der Marktplan konnte nicht gelesen werden."))
    }

    func testLateAnswerOfTheFirstStoreIsDropped() async {
        let context = makeContext()
        client.hold(StoreFixtures.layoutPath(a))
        let first = context.select(a)
        let requested = await eventually { client.requestedPaths.contains(StoreFixtures.layoutPath(a)) }
        XCTAssertTrue(requested)
        await context.select(b).value
        let revision = context.layoutRevision
        client.release(StoreFixtures.layoutPath(a))
        await first.value
        XCTAssertEqual(context.activeStore, b)
        XCTAssertEqual(context.layoutRevision, revision)
        XCTAssertEqual(context.selection, .ready)
    }

    func testSecondTapOnTheLoadingStoreSendsNoSecondRequest() async {
        let context = makeContext()
        context.select(a)
        await context.select(a).value
        XCTAssertEqual(client.requestedPaths, [StoreFixtures.layoutPath(a)])
        XCTAssertEqual(context.activeStore, a)
    }

    func testChosenStoreIsRestoredAtNextLaunch() async {
        await makeContext().select(a).value
        let next = makeContext()
        await next.restoreLastStore().value
        XCTAssertEqual(next.activeStore?.id, a.id)
        XCTAssertEqual(next.layout?.origin, .restored)
        XCTAssertEqual(next.layoutSource, .server)
        XCTAssertTrue(next.acceptsStoreSuggestion, "The shopper has not chosen a store in this run")
    }

    func testOfflineLaunchUsesTheOfflineCopy() async {
        await makeContext().select(a).value
        client.answers = [:]
        let next = makeContext()
        await next.restoreLastStore().value
        XCTAssertEqual(next.activeStore?.id, a.id)
        XCTAssertEqual(next.selection, .ready)
        XCTAssertTrue(next.layoutNotice?.hasPrefix("Offline-Kopie vom ") == true)
    }

    func testLaunchWithoutChosenStoreLoadsTheDefaultPlan() async {
        client.answers["/layout/current"] = .success(StoreFixtures.layout(["400/1"], shop: "Standard"))
        let context = makeContext()
        await context.restoreLastStore().value
        XCTAssertNil(context.activeStore)
        XCTAssertEqual(context.selection, .none)
        XCTAssertEqual(context.layoutSource, .server)
        XCTAssertEqual(context.layout?.data.shopName, "Standard")
    }

    func testDefaultPlanFallsBackToTheLatestSavedVersion() async {
        client.answers["/layout/history"] = .success(Data(#"{"versions": [{"layoutId": "v7", "shopName": "Alt"}]}"#.utf8))
        client.answers["/layout/versions/v7"] = .success(StoreFixtures.layout(["400/1"], shop: "Alt"))
        let context = makeContext()
        await context.restoreLastStore().value
        XCTAssertEqual(context.layout?.data.shopName, "Alt")
        XCTAssertEqual(context.layoutSource, .substitute)
    }

    func testSubstitutePlanIsNamed() async {
        client.answers[StoreFixtures.layoutPath(a)] = .success(StoreFixtures.layout(["310/1"], fallback: true))
        let context = makeContext()
        await context.select(a).value
        XCTAssertEqual(context.layoutNotice, "Ersatzplan (kein aktueller Marktplan)")
    }

    func testStoreListKeepsLastStoresAfterAFailure() async {
        let context = makeContext()
        let list = #"[{"id": "\#(a.id)", "storeCode": "A-1", "name": "Markt A", "city": "Linz"}]"#
        client.answers["/mobile/stores"] = .success(Data(list.utf8))
        await context.refreshStores()
        XCTAssertEqual(context.stores.map(\.id), [a.id])
        XCTAssertEqual(context.listState, .loaded)
        client.answers["/mobile/stores"] = .failure(.offline)
        await context.refreshStores()
        XCTAssertEqual(context.stores.count, 1)
        XCTAssertNotNil(context.listErrorMessage)
    }

    func testUnknownBeaconOnlyLeavesADetectedStore() async {
        client.answers["/layout/current"] = .success(StoreFixtures.layout(["400/1"]))
        let context = makeContext()
        await context.select(a).value
        context.leaveDetectedStore()
        XCTAssertEqual(context.activeStore, a)

        await context.select(b, origin: .beacon).value
        context.leaveDetectedStore()
        let left = await eventually { context.activeStore == nil }
        XCTAssertTrue(left)
    }

    func testPilotOnlySuggestsADetectedStore() async {
        let context = makeContext()
        let beacons = BeaconManager(storeContext: context, dependencies: .preview)
        await beacons.useDetectedStore(a, identityKey: "k")
        XCTAssertEqual(beacons.suggestedStore, a)
        XCTAssertNil(context.activeStore)

        beacons.dismissSuggestedStore()
        await context.select(b).value
        await beacons.useDetectedStore(a, identityKey: "k")
        XCTAssertNil(beacons.suggestedStore, "A store the shopper chose is not questioned")
        XCTAssertEqual(context.floor.elements.count, 3)
    }
}
