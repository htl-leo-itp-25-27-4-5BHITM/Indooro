import XCTest
@testable import IndooroModels
@testable import IndooroNavigation

/// EP-154 / add-shopper-list-refresh-by-ids (EP-79): from the refresh result to the route stop.
/// "Product returns": the item is a stop at its home shelf again. "Relocated item": the stop sits at the
/// new shelf and the tour planner orders it from there.
final class RefreshedListStopTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)
    private let now = Date(timeIntervalSinceReferenceDate: 100_000)

    private func element(_ json: String) throws -> LayoutElement {
        try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))
    }

    /// Shelves 1, 2, 3 at x = 0, 10, 20; entrance next to shelf 3 (right side).
    private func layout() throws -> [LayoutElement] {
        func shelf(_ id: Int, _ category: String, _ x: Int) throws -> LayoutElement {
            try element(#"{"id":\#(id),"type":"shelf","x":\#(x),"y":2,"width":2,"height":1,"category":"\#(category)"}"#)
        }
        return [
            try shelf(1, "310/1", 0), try shelf(2, "320/1", 10), try shelf(3, "450/2", 20),
            try element(#"{"id":9,"type":"entrance","x":22,"y":10,"width":2,"height":1}"#)
        ]
    }

    private func product(_ id: Int, _ code: String, _ availability: ProductAvailability? = nil,
                         _ reason: ProductUnavailableReason? = nil) -> Product {
        Product(id: id, name: "P\(id)", price: 1, layoutCode: code, availability: availability, availabilityReason: reason)
    }

    private func list(_ products: [Product]) -> ShoppingList {
        var l = ShoppingList(name: "L")
        l.items = products.enumerated().map { index, p in
            var i = ShoppingListItem(product: p)
            i.updatedAt = t0
            i.sortOrder = index
            return i
        }
        return l
    }

    private func snapshot(_ list: ShoppingList, _ elements: [LayoutElement]) -> ShoppingRouteSnapshot {
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: 30, gridHeight: 15, elements: elements)
        return ShoppingStopResolver.makeSnapshot(for: list, routeMode: .optimized, userPosition: nil, graph: graph, layoutElements: elements)
    }

    func testReturningProductIsRouteStopAtHomeShelfAgain() throws {
        let elements = try layout()
        let start = list([product(1, "310/1/1/1"), product(2, "320/1/1/1")])
        let gone = ShoppingListRefresh.apply([product(1, "310/1/1/1", .unavailable, .outOfStock)], to: start, now: now).list
        let before = snapshot(gone, elements)
        XCTAssertEqual(before.orderedStops.map(\.shelfID), [2])
        XCTAssertEqual(before.unavailableItems.map(\.id), [gone.items[0].id])

        let back = ShoppingListRefresh.apply([product(1, "310/1/1/1")], to: gone, now: now.addingTimeInterval(600))
        XCTAssertEqual(back.changedItemIDs, [gone.items[0].id])
        let after = snapshot(back.list, elements)
        XCTAssertEqual(Set(after.orderedStops.map(\.shelfID)), [1, 2])
        let homeStop = try XCTUnwrap(after.orderedStops.first { $0.shelfID == 1 })
        XCTAssertEqual(homeStop.items.map(\.id), [back.list.items[0].id])
        XCTAssertTrue(after.unavailableItems.isEmpty)
        XCTAssertEqual(after.totalStopCount, 2)
        XCTAssertEqual(after.remainingProductCount, 2)
    }

    func testRelocatedItemIsStopAtNewShelfAndOrderedByTourPlanner() throws {
        let elements = try layout()
        let start = list([product(1, "310/1/1/1"), product(2, "320/1/1/1")])
        // Entrance is next to shelf 3: before the move the tour goes shelf 2 then shelf 1.
        XCTAssertEqual(snapshot(start, elements).orderedStops.map(\.shelfID), [2, 1])

        let moved = ShoppingListRefresh.apply([product(1, "450/2/1/1", .relocated)], to: start, now: now).list
        let after = snapshot(moved, elements)
        XCTAssertEqual(after.orderedStops.map(\.shelfID), [3, 2])
        XCTAssertEqual(after.orderedStops[0].items.map(\.id), [moved.items[0].id])
        XCTAssertEqual(after.currentStop?.shelfID, 3)
        XCTAssertTrue(after.unavailableItems.isEmpty)
        XCTAssertEqual(after.totalStopCount, 2)
    }
}
