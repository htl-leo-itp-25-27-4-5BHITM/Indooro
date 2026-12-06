import XCTest
@testable import IndooroModels

/// add-shopper-list-refresh-by-ids: the four optional availability keys on stored list items.
/// (Separate file from ShoppingListDecodingTests to keep clear of other open Swift PRs.)
final class ShoppingItemAvailabilityDecodingTests: XCTestCase {

    private let base = "\"id\": \"0a9b8c7d-6e5f-4a3b-8c2d-1e0f9a8b7c6d\", \"productID\": 7, \"name\": \"Milch\", \"quantity\": 1, \"status\": \"open\", \"addedAt\": 1, \"updatedAt\": 2, \"layoutCode\": \"310/1/1/1\""

    private func decode(_ extra: String = "") throws -> ShoppingListItem {
        try JSONDecoder().decode(ShoppingListItem.self, from: Data("{\(base)\(extra)}".utf8))
    }

    func testOldStoredItemDecodesAsAvailable() throws {
        let item = try decode()
        XCTAssertNil(item.availability)
        XCTAssertNil(item.availabilityReason)
        XCTAssertNil(item.previousLayoutCode)
        XCTAssertNil(item.availabilityCheckedAt)
        XCTAssertTrue(item.isRoutable)
        XCTAssertNil(ShoppingItemNotice.text(for: item))
    }

    func testItemWithKeysRoundTrips() throws {
        var item = try decode()
        item.availability = .relocated
        item.availabilityReason = nil
        item.previousLayoutCode = "310/1/1/1"
        item.availabilityCheckedAt = Date(timeIntervalSinceReferenceDate: 1234)
        let data = try JSONEncoder().encode(item)
        XCTAssertEqual(try JSONDecoder().decode(ShoppingListItem.self, from: data), item)

        var gone = try decode()
        gone.availability = .unavailable
        gone.availabilityReason = .outOfStock
        let goneData = try JSONEncoder().encode(gone)
        XCTAssertEqual(try JSONDecoder().decode(ShoppingListItem.self, from: goneData), gone)
    }

    func testAvailableItemEncodesWithoutNewKeys() throws {
        let item = try decode()
        let data = try JSONEncoder().encode(item)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["availability", "availabilityReason", "previousLayoutCode", "availabilityCheckedAt"] {
            XCTAssertNil(object[key], key)
        }
    }

    func testUnknownStoredAvailabilityDoesNotDropTheItem() throws {
        let item = try decode(", \"availability\": \"somethingNew\", \"availabilityReason\": 4")
        XCTAssertNil(item.availability)
        XCTAssertNil(item.availabilityReason)
        XCTAssertEqual(item.name, "Milch")
    }
}
