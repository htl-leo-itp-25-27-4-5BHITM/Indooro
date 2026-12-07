import XCTest
@testable import IndooroModels

/// add-shopper-list-refresh-by-ids tasks 4.4/4.5 (portable part): throttle, batching, generation, store check,
/// failure handling and replan rule of the refresh coordinator, with a stub host and no network.
@MainActor
final class ShoppingListRefreshCoordinatorTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    private final class Host: ShoppingListRefreshHost {
        var list: ShoppingList
        var storeKey: String? = "S1"
        var tourActive = false
        var answers: (([Int]) -> [Product]) = { ids in ids.map { Product(id: $0, name: "P\($0)", price: 1, layoutCode: "9/9/9/9") } }
        var failOnCall: Set<Int> = []          // 1-based fetch call numbers that throw
        var gate: ((Int, [Int]) async -> Void)?  // suspends a fetch call (call number, ids)
        private(set) var fetches: [[Int]] = []
        private(set) var fetchStoreKeys: [String] = []
        private(set) var applyCalls = 0
        private(set) var lastChanged: [UUID] = []
        private(set) var replans = 0
        var inFlight = 0
        var maxInFlight = 0
        var now: Date

        struct Failure: Error {}

        init(list: ShoppingList, now: Date) { self.list = list; self.now = now }

        func refreshList(id: UUID) -> ShoppingList? { list.id == id ? list : nil }
        var refreshStoreKey: String? { storeKey }
        func isTourActive(listID: UUID) -> Bool { tourActive }
        func replanAfterRefresh() { replans += 1 }

        func fetchProducts(ids: [Int], storeKey: String) async throws -> [Product] {
            fetches.append(ids)
            fetchStoreKeys.append(storeKey)
            let call = fetches.count
            inFlight += 1
            maxInFlight = max(maxInFlight, inFlight)
            defer { inFlight -= 1 }
            if let gate { await gate(call, ids) }
            if failOnCall.contains(call) { throw Failure() }
            return answers(ids)
        }

        func applyRefresh(listID: UUID, products: [Product], now: Date) -> ShoppingListRefresh.Result? {
            applyCalls += 1
            let result = ShoppingListRefresh.apply(products, to: list, now: now)
            list = result.list
            lastChanged = result.changedItemIDs
            return result
        }
    }

    private func makeList(ids: [Int], checkedAt: Date? = nil) -> ShoppingList {
        var l = ShoppingList(name: "L")
        l.items = ids.map { id in
            var i = ShoppingListItem(product: Product(id: id, name: "P\(id)", price: 1, layoutCode: "1/1/1/1"), quantity: 1)
            i.availabilityCheckedAt = checkedAt
            return i
        }
        return l
    }

    private func make(ids: [Int], checkedAt: Date? = nil) -> (Host, ShoppingListRefreshCoordinator) {
        let host = Host(list: makeList(ids: ids, checkedAt: checkedAt), now: t0)
        return (host, ShoppingListRefreshCoordinator(host: host))
    }

    func testThrottledWhenCheckedRecently() async {
        let (host, c) = make(ids: [1, 2], checkedAt: t0.addingTimeInterval(-120))
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .notDue)
        XCTAssertTrue(host.fetches.isEmpty)
    }

    func testDueAfterThrottleIntervalSetsCheckDates() async {
        let (host, c) = make(ids: [1, 2], checkedAt: t0.addingTimeInterval(-301))
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(host.fetches, [[1, 2]])
        XCTAssertEqual(outcome, .completed(changed: 2))
        XCTAssertTrue(host.list.items.allSatisfy { $0.availabilityCheckedAt == t0 })
    }

    func testNoStoreMeansNoRequest() async {
        let (host, c) = make(ids: [1])
        host.storeKey = nil
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .noStore)
        XCTAssertTrue(host.fetches.isEmpty)
    }

    func testUnknownListAndListWithoutProductItems() async {
        let (host, c) = make(ids: [])
        let missing = await c.refreshIfDue(listID: UUID(), now: t0)
        XCTAssertEqual(missing, .noList)
        let empty = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(empty, .notDue)
        XCTAssertTrue(host.fetches.isEmpty)
    }

    func testTwoHundredThirtyIdsAreFetchedInThreeSequentialBatches() async {
        let (host, c) = make(ids: Array(1...230))
        _ = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(host.fetches.map(\.count), [100, 100, 30])
        XCTAssertEqual(host.fetches.first?.first, 1)
        XCTAssertEqual(host.fetches.last?.last, 230)
        XCTAssertEqual(host.maxInFlight, 1)
        XCTAssertEqual(host.applyCalls, 1, "one apply, so the manager persists once")
        XCTAssertEqual(Set(host.fetchStoreKeys), ["S1"])
    }

    func testFailureChangesNothingAndSetsNoCheckDate() async {
        let (host, c) = make(ids: [1, 2])
        host.failOnCall = [1]
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(host.applyCalls, 0)
        XCTAssertTrue(host.list.items.allSatisfy { $0.availabilityCheckedAt == nil && $0.layoutCode == "1/1/1/1" })
        // the next trigger retries at once
        host.failOnCall = []
        let retry = await c.refreshIfDue(listID: host.list.id, now: t0.addingTimeInterval(1))
        XCTAssertEqual(retry, .completed(changed: 2))
    }

    func testNotFoundBehavesLikeAnyFailure() async {
        let (host, c) = make(ids: [1])
        host.failOnCall = [1]
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .failed)
        XCTAssertNil(host.list.items[0].availabilityCheckedAt)
    }

    func testPartialBatchFailureKeepsEarlierResults() async {
        let (host, c) = make(ids: Array(1...150))
        host.failOnCall = [2]
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .partial(changed: 100))
        let checked = host.list.items.filter { $0.availabilityCheckedAt != nil }.compactMap(\.productID)
        XCTAssertEqual(Set(checked), Set(1...100))
    }

    func testStoreChangeDuringRefreshDiscardsAnswer() async {
        let (host, c) = make(ids: [1])
        host.gate = { [unowned host] _, _ in host.storeKey = "S2" }
        let outcome = await c.refreshIfDue(listID: host.list.id, now: t0)
        XCTAssertEqual(outcome, .discarded)
        XCTAssertEqual(host.applyCalls, 0)
        XCTAssertNil(host.list.items[0].availabilityCheckedAt)
    }

    func testOlderRefreshIsDiscardedWhenNewerWasStarted() async {
        let (host, c) = make(ids: [1])
        var releaseFirst: CheckedContinuation<Void, Never>?
        host.gate = { call, _ in
            if call == 1 { await withCheckedContinuation { releaseFirst = $0 } }
        }
        let listID = host.list.id
        let first = Task { @MainActor in await c.refreshIfDue(listID: listID, now: self.t0) }
        while releaseFirst == nil { await Task.yield() }
        host.answers = { ids in ids.map { Product(id: $0, name: "P", price: 1, layoutCode: "2/2/2/2") } }
        let second = await c.refreshIfDue(listID: listID, now: t0)
        XCTAssertEqual(second, .completed(changed: 1))
        host.answers = { ids in ids.map { Product(id: $0, name: "P", price: 1, layoutCode: "3/3/3/3") } }
        releaseFirst?.resume()
        let firstOutcome = await first.value
        XCTAssertEqual(firstOutcome, .discarded)
        XCTAssertEqual(host.list.items[0].layoutCode, "2/2/2/2", "the stale answer must not overwrite the newer state")
        XCTAssertEqual(host.applyCalls, 1)
    }

    func testReplanOnlyWhenSomethingChangedAndTourIsActive() async {
        // changed + tour active: replan
        let (h1, c1) = make(ids: [1])
        h1.tourActive = true
        _ = await c1.refreshIfDue(listID: h1.list.id, now: t0)
        XCTAssertEqual(h1.replans, 1)
        // changed, no tour: no replan
        let (h2, c2) = make(ids: [1])
        _ = await c2.refreshIfDue(listID: h2.list.id, now: t0)
        XCTAssertEqual(h2.replans, 0)
        // tour active, answer equals stored state: no replan
        let (h3, c3) = make(ids: [1])
        h3.tourActive = true
        h3.answers = { ids in ids.map { Product(id: $0, name: "P", price: 1, layoutCode: "1/1/1/1") } }
        let outcome = await c3.refreshIfDue(listID: h3.list.id, now: t0)
        XCTAssertEqual(outcome, .completed(changed: 0))
        XCTAssertEqual(h3.replans, 0)
    }
}
