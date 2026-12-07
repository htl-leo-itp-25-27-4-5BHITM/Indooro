import XCTest
@testable import IndooroModels

final class OfferItemCodingTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testInitFromOfferSetsFieldsOneByOne() {
        let offer = OfferStopRulesTests.offer()
        let item = ShoppingListItem(offer: offer, now: now)
        XCTAssertNil(item.productID)
        XCTAssertEqual(item.name, "Butter 250 g")
        XCTAssertEqual(item.price, 1.79)
        XCTAssertEqual(item.layoutCode, "330/2/1/1")
        XCTAssertEqual(item.quantity, 1)
        XCTAssertEqual(item.status, .open)
        XCTAssertEqual(item.offerID, "o1")
        XCTAssertEqual(item.offerLabel, "Wochenaktion")
        XCTAssertEqual(item.offerValidTo, "2026-12-12")
        XCTAssertEqual(item.addedAt, now)
        XCTAssertEqual(item.updatedAt, now)
        XCTAssertNil(item.note)
        XCTAssertNil(item.sortOrder)
        XCTAssertNil(item.sourceRecipeId)
        XCTAssertFalse(item.addedFromUpsell)
    }

    func testNewItemRoundTripsWithTheThreeKeys() throws {
        let item = ShoppingListItem(offer: OfferStopRulesTests.offer(), now: now)
        let data = try JSONEncoder().encode(item)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["offerID"] as? String, "o1")
        XCTAssertEqual(object["offerLabel"] as? String, "Wochenaktion")
        XCTAssertEqual(object["offerValidTo"] as? String, "2026-12-12")
        let decoded = try JSONDecoder().decode(ShoppingListItem.self, from: data)
        XCTAssertEqual(decoded, item)
    }

    func testOldStoredListDecodesAndEncodesWithoutOfferKeys() throws {
        let list = try JSONDecoder().decode(ShoppingList.self, from: ModelFixtures.data("shopping-list-v1.json"))
        for item in list.items {
            XCTAssertNil(item.offerID)
            XCTAssertNil(item.offerLabel)
            XCTAssertNil(item.offerValidTo)
        }
        let data = try JSONEncoder().encode(list)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("offerID"))
        XCTAssertFalse(text.contains("offerLabel"))
        XCTAssertFalse(text.contains("offerValidTo"))
    }

    func testRegularItemOfTheSameProductIsUntouchedWhenOfferItemIsAdded() {
        let product = Product(id: 42, name: "Butter 250 g", price: 2.49, layoutCode: "310/1/1/1")
        let regular = ShoppingListItem(product: product)
        var list = ShoppingList(name: "T")
        list.items = [regular]
        let before = list.items[0]
        list.items.append(ShoppingListItem(offer: OfferStopRulesTests.offer(), now: now))
        XCTAssertEqual(list.items.count, 2)
        XCTAssertEqual(list.items[0], before)
        XCTAssertEqual(list.items[0].layoutCode, "310/1/1/1")
    }

    func testTransferDoesNotCarryOfferItems() {
        let item = ShoppingListItem(offer: OfferStopRulesTests.offer(), now: now)
        // The transfer format needs a product id; an offer item has none and is skipped, not crashing.
        XCTAssertNil(ShoppingTransferItem(item: item))
    }

    func testOfferItemHasNoProductIDSoProductRefreshSkipsIt() {
        // EP-79 (ShoppingListRefresh) is not merged yet: this pins the property it relies on,
        // "open items with a product id are refreshed".
        let item = ShoppingListItem(offer: OfferStopRulesTests.offer(), now: now)
        XCTAssertEqual(item.status, .open)
        XCTAssertNil(item.productID)
    }

    func testOfferItemIsEndedAfterItsLastDay() {
        let item = ShoppingListItem(offer: OfferStopRulesTests.offer(), now: now)
        let after = ISO8601DateFormatter().date(from: "2026-12-12T23:30:00Z")!
        XCTAssertTrue(item.isOfferEnded(on: after))
        let on = ISO8601DateFormatter().date(from: "2026-12-12T22:30:00Z")!
        XCTAssertFalse(item.isOfferEnded(on: on))
        let regular = ShoppingListItem(freeIngredientName: "Salz", sourceRecipeId: nil, sourceRecipeName: nil, ingredientQuantity: nil, ingredientUnit: nil)
        XCTAssertFalse(regular.isOfferEnded(on: after))
    }
}
