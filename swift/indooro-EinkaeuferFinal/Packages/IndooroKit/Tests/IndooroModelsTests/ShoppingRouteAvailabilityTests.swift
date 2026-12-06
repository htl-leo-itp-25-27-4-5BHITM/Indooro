import XCTest
@testable import IndooroModels

final class ShoppingRouteAvailabilityTests: XCTestCase {

    private func item(_ id: Int, _ availability: ProductAvailability? = nil, status: ShoppingListItemStatus = .open,
                      quantity: Int = 1) -> ShoppingListItem {
        var i = ShoppingListItem(product: Product(id: id, name: "P\(id)", price: 1, layoutCode: "1/1/1/1"), quantity: quantity)
        i.availability = availability
        i.status = status
        return i
    }

    func testIsRoutable() {
        XCTAssertTrue(item(1).isRoutable)
        XCTAssertTrue(item(1, .relocated).isRoutable)
        XCTAssertTrue(item(1, .available).isRoutable)
        XCTAssertFalse(item(1, .unavailable).isRoutable)
        XCTAssertFalse(item(1, nil, status: .done).isRoutable)
    }

    func testPartition() {
        let a = item(1), b = item(2, .unavailable), c = item(3, .relocated)
        let result = ShoppingItemRouting.partition(openItems: [a, b, c])
        XCTAssertEqual(result.routable.map(\.id), [a.id, c.id])
        XCTAssertEqual(result.unavailable.map(\.id), [b.id])
    }

    private func snapshot(stops: [ShoppingStop] = [], unresolved: [ShoppingListItem] = [], completed: [ShoppingListItem] = [],
                          unavailable: [ShoppingListItem]? = nil, totalStops: Int, totalProducts: Int) -> ShoppingRouteSnapshot {
        if let unavailable {
            return ShoppingRouteSnapshot(listID: UUID(), listName: "L", routeMode: .optimized, orderedStops: stops,
                                         unresolvedItems: unresolved, completedItems: completed, totalStopCount: totalStops,
                                         totalProductCount: totalProducts, unavailableItems: unavailable)
        }
        return ShoppingRouteSnapshot(listID: UUID(), listName: "L", routeMode: .optimized, orderedStops: stops,
                                     unresolvedItems: unresolved, completedItems: completed, totalStopCount: totalStops,
                                     totalProductCount: totalProducts)
    }

    func testExistingInitialiserCallsStayValid() {
        let s = snapshot(totalStops: 0, totalProducts: 0)
        XCTAssertTrue(s.unavailableItems.isEmpty)
        XCTAssertEqual(s.unavailableProductCount, 0)
    }

    func testOnlyUnavailableItemsRemainFinishesTour() {
        let done = item(1, status: .done, quantity: 2)
        let gone = item(2, .unavailable, quantity: 3)
        let s = snapshot(completed: [done], unavailable: [gone], totalStops: 1, totalProducts: 2)
        XCTAssertNil(s.currentStop)
        XCTAssertNil(s.currentStopNumber)
        XCTAssertEqual(s.remainingProductCount, 0)
        XCTAssertEqual(s.remainingStopCount, 0)
        XCTAssertEqual(s.progressFraction, 1)
        XCTAssertEqual(s.unavailableProductCount, 3)
    }

    func testUnavailableNotInRemainingCount() {
        let open = item(1, quantity: 2)
        let stop = ShoppingStop(id: "s", shelfID: 1, title: "T", mapPoint: .zero, items: [open], orderSeed: 0)
        let gone = item(2, .unavailable, quantity: 5)
        let s = snapshot(stops: [stop], unavailable: [gone], totalStops: 1, totalProducts: 2)
        XCTAssertEqual(s.remainingProductCount, 2)
        XCTAssertEqual(s.currentStopNumber, 1)
        XCTAssertEqual(s.progressFraction, 0)
    }

    func testNoticeTexts() {
        func make(_ a: ProductAvailability?, _ r: ProductUnavailableReason? = nil) -> ShoppingListItem {
            var i = item(1, a); i.availabilityReason = r; i.name = "Milch"; i.layoutCode = "310/1/1/1"; i.previousLayoutCode = "450/2/1/1"
            return i
        }
        let cases: [(ShoppingListItem, String?, String?)] = [
            (make(.relocated), "Verlegt – neuer Platz in der Karte", "Milch, verlegt, neuer Platz in der Karte"),
            (make(.unavailable, .outOfStock), "Derzeit nicht verfügbar", "Milch, derzeit nicht verfügbar"),
            (make(.unavailable, .discontinued), "Nicht mehr im Sortiment", "Milch, nicht mehr im Sortiment"),
            (make(.unavailable), "Derzeit nicht verfügbar", "Milch, derzeit nicht verfügbar"),
            (make(nil), nil, nil),
            (make(.available), nil, nil),
        ]
        for (i, text, label) in cases {
            XCTAssertEqual(ShoppingItemNotice.text(for: i), text)
            XCTAssertEqual(ShoppingItemNotice.accessibilityLabel(for: i), label)
            for s in [text, label].compactMap({ $0 }) {
                XCTAssertFalse(s.contains("/"), s)
                XCTAssertFalse(s.contains("310"), s)
            }
        }
    }

    // MARK: list row subtitle and section title (task 5.2, pure part)

    func testSectionTitle() {
        XCTAssertEqual(ShoppingItemNotice.unavailableSectionTitle, "Nicht verfügbar")
    }

    func testListSubtitleWithoutUnavailableItemsIsUnchanged() {
        var list = ShoppingList(name: "L")
        list.items = [item(1), item(2, status: .done)]
        XCTAssertEqual(list.unavailableItemCount, 0)
        XCTAssertEqual(list.rowSubtitle, "1 offen, 1 erledigt")
    }

    func testListSubtitleCountsUnavailableQuantityAndSplitsItFromOpen() {
        var list = ShoppingList(name: "L")
        list.items = [item(1), item(2, .unavailable, quantity: 2), item(3, .relocated), item(4, .unavailable, status: .done)]
        XCTAssertEqual(list.unavailableItemCount, 2, "only open unavailable items")
        XCTAssertEqual(list.rowSubtitle, "2 offen, 2 nicht verfügbar, 1 erledigt")
    }
}
