import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroModels
@testable import IndooroNavigation

/// EP-80 add-ios-offer-stop-in-route, scenario "The item becomes a stop": an offer item with layout code
/// `330/2/1/1` is part of the stop of the shelf that code resolves to, and the tour planner orders that stop
/// like any other.
final class OfferItemStopTests: XCTestCase {
    private func shelf(_ id: Int, category: String, x: Double) throws -> LayoutElement {
        let json = #"{"id":\#(id),"type":"shelf","x":\#(x),"y":2,"width":2,"height":1,"category":"\#(category)"}"#
        return try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))
    }

    private func layout() throws -> [LayoutElement] {
        [try shelf(1, category: "310/1", x: 0), try shelf(2, category: "330/2", x: 10), try shelf(3, category: "450/2", x: 20)]
    }

    /// `order` fixes the list order, so the tests do not depend on creation times.
    private func regular(_ id: Int, _ code: String, order: Int = 0) -> ShoppingListItem {
        var item = ShoppingListItem(product: Product(id: id, name: "P\(id)", price: 1, layoutCode: code), quantity: 1)
        item.sortOrder = order
        return item
    }

    private func offerItem(order: Int = 0) -> ShoppingListItem {
        let offer = StoreOffer(
            id: "o1", productID: 42, productName: "Butter 250 g", regularPrice: 2.49, offerPrice: 1.79,
            label: "Wochenaktion", validTo: "2026-12-12",
            placement: OfferPlacement(layoutCode: "330/2/1/1", shelfElementId: "2"), routeStop: true
        )
        var item = ShoppingListItem(offer: offer, now: Date(timeIntervalSince1970: 0))
        item.sortOrder = order
        return item
    }

    private func list(_ items: [ShoppingListItem]) -> ShoppingList {
        var l = ShoppingList(name: "L")
        l.items = items
        return l
    }

    func testOfferItemIsPartOfTheStopOfItsShelf() throws {
        let offer = offerItem()
        let regularAtOfferShelf = regular(2, "330/2/1/1")
        let snapshot = ShoppingStopResolver.makeSnapshot(
            for: list([regular(1, "310/1/1/1"), regularAtOfferShelf, offer]),
            routeMode: .listOrder, userPosition: nil, graph: nil, layoutElements: try layout()
        )
        XCTAssertTrue(snapshot.unresolvedItems.isEmpty)
        let stop = try XCTUnwrap(snapshot.orderedStops.first { $0.items.contains { $0.id == offer.id } })
        XCTAssertEqual(stop.shelfID, 2)
        XCTAssertEqual(Set(stop.items.map(\.id)), [regularAtOfferShelf.id, offer.id])
        XCTAssertEqual(snapshot.orderedStops.count, 2)
    }

    func testOfferOnlyShelfBecomesItsOwnStop() throws {
        let offer = offerItem()
        let resolved = ShoppingStopResolver.resolve(for: list([offer]), layoutElements: try layout())
        XCTAssertEqual(resolved.stops.map(\.id), ["shelf-2"])
        XCTAssertEqual(resolved.stops.first?.items.map(\.id), [offer.id])
        XCTAssertEqual(resolved.totalStopCount, 1)
    }

    func testTourPlannerOrdersTheOfferStopLikeAnyOther() throws {
        let items = [regular(1, "310/1/1/1", order: 1), offerItem(order: 2), regular(3, "450/2/1/1", order: 3)]
        let elements = try layout()
        let start = SIMD2<Float>(19, 2.5)
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: 40, gridHeight: 30, elements: [])

        // The planner moves the offer stop in the order exactly as it moves a regular stop at the same shelf.
        let withOffer = ShoppingStopResolver.resolve(for: list(items), layoutElements: elements)
        let plain = [items[0], regular(2, "330/2/1/1", order: 2), items[2]]
        let withRegular = ShoppingStopResolver.resolve(for: list(plain), layoutElements: elements)

        let listOrder = ShoppingStopResolver.orderedStops(withOffer.stops, start: nil, graph: nil, mode: .listOrder)
        XCTAssertEqual(listOrder.map(\.id), ["shelf-1", "shelf-2", "shelf-3"])

        let optimized = ShoppingStopResolver.orderedStops(withOffer.stops, start: start, graph: graph, mode: .optimized)
        XCTAssertEqual(optimized.map(\.id), ["shelf-3", "shelf-2", "shelf-1"])
        XCTAssertEqual(
            optimized.map(\.id),
            ShoppingStopResolver.orderedStops(withRegular.stops, start: start, graph: graph, mode: .optimized).map(\.id)
        )
    }
}
