import XCTest
@testable import IndooroModels

final class ShoppingListRefreshTests: XCTestCase {

    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)
    private let now = Date(timeIntervalSinceReferenceDate: 100_000)

    private func product(_ id: Int, _ code: String, _ availability: ProductAvailability? = nil,
                         _ reason: ProductUnavailableReason? = nil) -> Product {
        Product(id: id, name: "P\(id)", price: 1, layoutCode: code, availability: availability, availabilityReason: reason)
    }

    private func list(_ items: [ShoppingListItem]) -> ShoppingList {
        var l = ShoppingList(name: "Test")
        l.items = items
        return l
    }

    private func item(_ id: Int, _ code: String = "310/1/1/1") -> ShoppingListItem {
        var i = ShoppingListItem(product: product(id, code))
        i.updatedAt = t0
        return i
    }

    // MARK: ids and batches

    func testProductIDsOpenDistinctAscendingFreeTextExcluded() {
        var done = item(9); done.status = .done
        let free = ShoppingListItem(freeIngredientName: "Salz", sourceRecipeId: nil, sourceRecipeName: nil, ingredientQuantity: nil, ingredientUnit: nil)
        let l = list([item(5), item(2), item(5), done, free])
        XCTAssertEqual(ShoppingListRefresh.productIDs(in: l), [2, 5])
        XCTAssertEqual(ShoppingListRefresh.productIDs(in: list([])), [])
    }

    func testOfferItemIsNotAmongTheIdsToAskFor() {
        let offerItem = ShoppingListItem(offer: OfferStopRulesTests.offer(), now: t0)
        XCTAssertNil(offerItem.productID)
        let l = list([item(5), offerItem, item(2)])
        XCTAssertEqual(ShoppingListRefresh.productIDs(in: l), [2, 5])
        XCTAssertEqual(ShoppingListRefresh.productIDs(in: list([offerItem])), [])
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [offerItem], now: now))
    }

    func testBatches() {
        func sizes(_ n: Int) -> [Int] { ShoppingListRefresh.batches(Array(0..<n)).map(\.count) }
        XCTAssertEqual(sizes(0), [])
        XCTAssertEqual(sizes(1), [1])
        XCTAssertEqual(sizes(100), [100])
        XCTAssertEqual(sizes(101), [100, 1])
        XCTAssertEqual(sizes(230), [100, 100, 30])
        XCTAssertEqual(ShoppingListRefresh.batches([1, 2, 3], size: 2), [[1, 2], [3]])
    }

    // MARK: apply

    func testRelocatedRememberedPreviousPlace() {
        let l = list([item(1)])
        let r = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: l, now: now)
        let i = r.list.items[0]
        XCTAssertEqual(i.layoutCode, "450/2/1/1")
        XCTAssertEqual(i.availability, .relocated)
        XCTAssertEqual(i.previousLayoutCode, "310/1/1/1")
        XCTAssertNil(i.availabilityReason)
        XCTAssertEqual(i.status, .open)
        XCTAssertEqual(i.name, "P1")
        XCTAssertEqual(i.updatedAt, now)
        XCTAssertEqual(i.availabilityCheckedAt, now)
        XCTAssertEqual(r.changedItemIDs, [i.id])
    }

    func testRelocatedTwiceUsesPlaceBeforeSecondMove() {
        let first = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: list([item(1)]), now: now).list
        let second = ShoppingListRefresh.apply([product(1, "520/1/1/1", .relocated)], to: first, now: now).list
        XCTAssertEqual(second.items[0].layoutCode, "520/1/1/1")
        XCTAssertEqual(second.items[0].previousLayoutCode, "450/2/1/1")
    }

    func testRelocatedAgainToSamePlaceKeepsStoredPrevious() {
        let first = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: list([item(1)]), now: now).list
        let later = now.addingTimeInterval(600)
        let again = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: first, now: later)
        XCTAssertEqual(again.list.items[0].previousLayoutCode, "310/1/1/1")
        XCTAssertTrue(again.changedItemIDs.isEmpty)
        XCTAssertEqual(again.list.items[0].updatedAt, now)
        XCTAssertEqual(again.list.items[0].availabilityCheckedAt, later)
    }

    func testRelocatedToPlaceItAlreadyHasStoresNoPrevious() {
        let r = ShoppingListRefresh.apply([product(1, "310/1/1/1", .relocated)], to: list([item(1)]), now: now)
        XCTAssertNil(r.list.items[0].previousLayoutCode)
        XCTAssertEqual(r.list.items[0].availability, .relocated)
    }

    func testBackToAvailableRestoresHomeAndClearsFields() {
        let moved = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: list([item(1)]), now: now).list
        let r = ShoppingListRefresh.apply([product(1, "310/1/1/1")], to: moved, now: now.addingTimeInterval(600))
        let i = r.list.items[0]
        XCTAssertEqual(i.layoutCode, "310/1/1/1")
        XCTAssertNil(i.availability)
        XCTAssertNil(i.availabilityReason)
        XCTAssertNil(i.previousLayoutCode)
        XCTAssertEqual(r.changedItemIDs, [i.id])
        let explicit = ShoppingListRefresh.apply([product(1, "310/1/1/1", .available)], to: moved, now: now)
        XCTAssertNil(explicit.list.items[0].availability)
    }

    func testUnavailableKeepsHomeShelfAndReason() {
        let r = ShoppingListRefresh.apply([product(1, "310/1/1/1", .unavailable, .discontinued)], to: list([item(1)]), now: now)
        let i = r.list.items[0]
        XCTAssertEqual(i.availability, .unavailable)
        XCTAssertEqual(i.availabilityReason, .discontinued)
        XCTAssertEqual(i.layoutCode, "310/1/1/1")
        XCTAssertNil(i.previousLayoutCode)
        XCTAssertEqual(i.status, .open)
        XCTAssertFalse(i.isRoutable)
    }

    func testUnavailableAfterRelocationClearsPrevious() {
        let moved = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: list([item(1)]), now: now).list
        let r = ShoppingListRefresh.apply([product(1, "450/2/1/1", .unavailable, .outOfStock)], to: moved, now: now)
        XCTAssertNil(r.list.items[0].previousLayoutCode)
    }

    func testNothingChangedOnlySetsCheckDate() {
        let r = ShoppingListRefresh.apply([product(1, "310/1/1/1")], to: list([item(1)]), now: now)
        XCTAssertEqual(r.list.items[0].updatedAt, t0)
        XCTAssertEqual(r.list.items[0].availabilityCheckedAt, now)
        XCTAssertTrue(r.changedItemIDs.isEmpty)
    }

    func testItemNoLongerOpenIsUntouched() {
        var done = item(1); done.status = .done
        var missing = item(2); missing.status = .missing
        let r = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated), product(2, "1/1/1/1")], to: list([done, missing]), now: now)
        XCTAssertEqual(r.list.items, [done, missing])
        XCTAssertTrue(r.changedItemIDs.isEmpty)
        XCTAssertTrue(r.unknownProductIDs.isEmpty)
    }

    func testAbsentProductIsReportedAndUntouched() {
        let a = item(1), b = item(2)
        let r = ShoppingListRefresh.apply([product(1, "310/1/1/1")], to: list([a, b]), now: now)
        XCTAssertEqual(r.unknownProductIDs, [2])
        XCTAssertEqual(r.list.items[1], b)
        XCTAssertNil(r.list.items[1].availability)
    }

    func testRepeatedIdFirstWins() {
        let r = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated), product(1, "999/1/1/1")], to: list([item(1)]), now: now)
        XCTAssertEqual(r.list.items[0].layoutCode, "450/2/1/1")
    }

    func testBlankAnsweredLayoutCodeKeepsStoredPlace() {
        let r = ShoppingListRefresh.apply([product(1, "  ", .unavailable, .outOfStock)], to: list([item(1)]), now: now)
        XCTAssertEqual(r.list.items[0].layoutCode, "310/1/1/1")
        XCTAssertEqual(r.list.items[0].availability, .unavailable)
    }

    func testFreeTextItemsAreNeverChanged() {
        let free = ShoppingListItem(freeIngredientName: "Salz", sourceRecipeId: nil, sourceRecipeName: nil, ingredientQuantity: nil, ingredientUnit: nil)
        let r = ShoppingListRefresh.apply([product(1, "1/1/1/1")], to: list([free]), now: now)
        XCTAssertEqual(r.list.items, [free])
    }

    func testAppliedToCurrentListNotToACopy() {
        // The caller passes the list as it is at arrival; an item done meanwhile stays done.
        var current = list([item(1), item(2)])
        current.items[0].status = .done
        let r = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated), product(2, "450/2/1/1", .relocated)], to: current, now: now)
        XCTAssertEqual(r.list.items[0].layoutCode, "310/1/1/1")
        XCTAssertEqual(r.list.items[1].layoutCode, "450/2/1/1")
    }

    // MARK: isDue

    func testIsDue() {
        func checked(_ secondsAgo: TimeInterval?) -> ShoppingListItem {
            var i = item(1)
            i.availabilityCheckedAt = secondsAgo.map { now.addingTimeInterval(-$0) }
            return i
        }
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [checked(nil)], now: now))
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [checked(120)], now: now))
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [checked(299)], now: now))
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [checked(300)], now: now), "spec: only less than 300 s is throttled")
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [checked(301)], now: now))
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [checked(10), checked(301)], now: now))
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [checked(10), checked(nil)], now: now))
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [], now: now))
    }

    func testIsDueIgnoresItemsNeverRequested() {
        var done = item(1); done.status = .done
        let free = ShoppingListItem(freeIngredientName: "Salz", sourceRecipeId: nil, sourceRecipeName: nil, ingredientQuantity: nil, ingredientUnit: nil)
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [done, free], now: now))
    }

    // MARK: store of the place

    func testPlaceAndAvailabilityHoldOnlyInTheirStore() {
        var i = item(1); i.storeCode = "A"; i.availability = .unavailable
        XCTAssertEqual(i.seen(inStore: "A"), i)
        XCTAssertEqual(i.seen(inStore: nil), i)
        XCTAssertNil(i.seen(inStore: "B").layoutCode)
        XCTAssertNil(i.seen(inStore: "B").availability)
        XCTAssertNotNil(item(1).seen(inStore: "B").layoutCode, "stored before storeCode existed")
    }

    func testAnotherStoreIsDueAndTheAnswerTakesItOver() {
        var i = item(1); i.storeCode = "A"; i.availabilityCheckedAt = now
        XCTAssertFalse(ShoppingListRefresh.isDue(items: [i], now: now, storeCode: "A"))
        XCTAssertTrue(ShoppingListRefresh.isDue(items: [i], now: now, storeCode: "B"))
        let same = ShoppingListRefresh.apply([product(1, "310/1/1/1")], to: list([i]), now: now, storeCode: "B")
        XCTAssertEqual(same.list.items[0].storeCode, "B")
        XCTAssertEqual(same.changedItemIDs, [i.id], "the item gets its place back although the code is equal")
        let blank = ShoppingListRefresh.apply([product(1, "")], to: list([i]), now: now, storeCode: "B")
        XCTAssertEqual(blank.list.items[0].layoutCode, "", "the code of the other store is not carried over")
    }
}
