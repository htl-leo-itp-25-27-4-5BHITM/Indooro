import XCTest
@testable import IndooroModels
@testable import IndooroNavigation

/// add-shopper-list-refresh-by-ids task 3.1: unavailable items are no stops, relocated items sit at the new shelf.
final class ShoppingStopResolverTests: XCTestCase {
    private func shelf(_ id: Int, category: String, x: Double) throws -> LayoutElement {
        let json = #"{"id":\#(id),"type":"shelf","x":\#(x),"y":2,"width":2,"height":1,"category":"\#(category)"}"#
        return try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))
    }

    private func layout() throws -> [LayoutElement] {
        [try shelf(1, category: "310/1", x: 0), try shelf(2, category: "320/1", x: 10), try shelf(3, category: "450/2", x: 20)]
    }

    private func item(_ id: Int, _ code: String, _ availability: ProductAvailability? = nil,
                      status: ShoppingListItemStatus = .open, quantity: Int = 1) -> ShoppingListItem {
        var i = ShoppingListItem(product: Product(id: id, name: "P\(id)", price: 1, layoutCode: code), quantity: quantity)
        i.availability = availability
        i.status = status
        return i
    }

    private func list(_ items: [ShoppingListItem]) -> ShoppingList {
        var l = ShoppingList(name: "L")
        l.items = items
        return l
    }

    func testUnavailableItemIsNoStopAndNotUnresolved() throws {
        let a = item(1, "310/1/1/1"), b = item(2, "320/1/1/1", .unavailable), c = item(3, "450/2/1/1")
        let resolved = ShoppingStopResolver.resolve(for: list([a, b, c]), layoutElements: try layout())
        XCTAssertEqual(resolved.stops.count, 2)
        XCTAssertEqual(resolved.unavailableItems.map(\.id), [b.id])
        XCTAssertTrue(resolved.unresolvedItems.isEmpty)
        XCTAssertEqual(resolved.totalProductCount, 2)
        XCTAssertEqual(resolved.totalStopCount, 2)
        XCTAssertEqual(resolved.unavailableItems.first?.status, .open)
    }

    func testUnavailableItemWithoutShelfIsNotUnresolved() throws {
        let b = item(2, "999/9/1/1", .unavailable)
        let resolved = ShoppingStopResolver.resolve(for: list([b]), layoutElements: try layout())
        XCTAssertTrue(resolved.unresolvedItems.isEmpty)
        XCTAssertEqual(resolved.unavailableItems.count, 1)
    }

    func testDoneItemOnShelfStillCountsTowardsStopsAndTotals() throws {
        let a = item(1, "310/1/1/1", status: .done, quantity: 2), c = item(3, "450/2/1/1")
        let resolved = ShoppingStopResolver.resolve(for: list([a, c]), layoutElements: try layout())
        XCTAssertEqual(resolved.totalStopCount, 2)
        XCTAssertEqual(resolved.totalProductCount, 3)
    }

    func testRelocatedItemIsGroupedAtItsNewShelf() throws {
        let a = item(1, "450/2/1/1", .relocated), c = item(3, "450/2/1/1")
        let resolved = ShoppingStopResolver.resolve(for: list([a, c]), layoutElements: try layout())
        XCTAssertEqual(resolved.stops.count, 1)
        XCTAssertEqual(Set(resolved.stops[0].items.map(\.id)), [a.id, c.id])
        XCTAssertTrue(resolved.unavailableItems.isEmpty)
    }

    func testShelfWithOnlyUnavailableItemsIsNotCounted() throws {
        let a = item(1, "310/1/1/1", status: .done), b = item(2, "320/1/1/1", .unavailable)
        let resolved = ShoppingStopResolver.resolve(for: list([a, b]), layoutElements: try layout())
        let snapshot = ShoppingStopResolver.makeSnapshot(from: resolved, routeMode: .optimized, orderedStops: resolved.stops)
        XCTAssertEqual(snapshot.totalStopCount, 1)
        XCTAssertNil(snapshot.currentStop)
        XCTAssertEqual(snapshot.remainingProductCount, 0)
        XCTAssertEqual(snapshot.progressFraction, 1)
        XCTAssertEqual(snapshot.unavailableProductCount, 1)
    }

    func testReturningProductBecomesStopAgain() throws {
        var b = item(2, "320/1/1/1", .unavailable)
        XCTAssertEqual(ShoppingStopResolver.resolve(for: list([b]), layoutElements: try layout()).stops.count, 0)
        b.availability = nil
        let resolved = ShoppingStopResolver.resolve(for: list([b]), layoutElements: try layout())
        XCTAssertEqual(resolved.stops.count, 1)
        XCTAssertTrue(resolved.unavailableItems.isEmpty)
    }
}
