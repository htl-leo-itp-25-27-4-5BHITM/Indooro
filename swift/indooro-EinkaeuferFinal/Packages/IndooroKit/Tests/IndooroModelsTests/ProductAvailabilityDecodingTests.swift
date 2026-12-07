import XCTest
@testable import IndooroModels

/// add-shopper-list-refresh-by-ids: tolerant decoding of the EP-44 availability fields on `Product`.
final class ProductAvailabilityDecodingTests: XCTestCase {

    private func decode(_ extra: String) throws -> Product {
        let json = "{\"id\": 7, \"name\": \"Milch\", \"price\": 1.79, \"layoutCode\": \"310/1/1/1\"\(extra)}"
        return try JSONDecoder().decode(Product.self, from: Data(json.utf8))
    }

    func testProductWithoutFieldsHasNoAvailability() throws {
        let product = try decode("")
        XCTAssertNil(product.availability)
        XCTAssertNil(product.availabilityReason)
        XCTAssertEqual(product.layoutCode, "310/1/1/1")
    }

    func testKnownValues() throws {
        let product = try decode(", \"availability\": \"UNAVAILABLE\", \"availabilityReason\": \"OUT_OF_STOCK\"")
        XCTAssertEqual(product.availability, .unavailable)
        XCTAssertEqual(product.availabilityReason, .outOfStock)

        XCTAssertEqual(try decode(", \"availability\": \"RELOCATED\"").availability, .relocated)
        XCTAssertEqual(try decode(", \"availability\": \"AVAILABLE\"").availability, .available)
        XCTAssertEqual(try decode(", \"availabilityReason\": \"DISCONTINUED\"").availabilityReason, .discontinued)
    }

    func testUnknownValueYieldsNoAvailabilityAndKeepsProduct() throws {
        let product = try decode(", \"availability\": \"PAUSED\", \"availabilityReason\": \"SOMETHING\"")
        XCTAssertEqual(product.id, 7)
        XCTAssertNil(product.availability)
        XCTAssertNil(product.availabilityReason)
    }

    func testWrongTypeYieldsNoValueAndKeepsProduct() throws {
        let product = try decode(", \"availability\": 3, \"availabilityReason\": 5")
        XCTAssertEqual(product.name, "Milch")
        XCTAssertNil(product.availability)
        XCTAssertNil(product.availabilityReason)
        let nested = try decode(", \"availability\": {\"a\": 1}, \"availabilityReason\": [1]")
        XCTAssertNil(nested.availability)
        XCTAssertNil(nested.availabilityReason)
    }

    func testNullYieldsNoValue() throws {
        let product = try decode(", \"availability\": null, \"availabilityReason\": null")
        XCTAssertNil(product.availability)
        XCTAssertNil(product.availabilityReason)
    }

    func testLossyDecodingOfArrayKeepsProductWithBrokenAvailability() throws {
        let json = "[{\"id\": 1, \"name\": \"A\", \"price\": 1, \"layoutCode\": \"1/1/1/1\", \"availability\": 99}]"
        let products = try JSONDecoder().decode([Product].self, from: Data(json.utf8))
        XCTAssertEqual(products.count, 1)
    }

    func testEncodingWithoutAvailabilityHasExactlyTheOldKeys() throws {
        let product = Product(id: 7, name: "Milch", price: 1.79, layoutCode: "310/1/1/1")
        let data = try JSONEncoder().encode(product)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["id", "name", "price", "layoutCode"])
    }

    func testEncodingWritesWireValuesWhenSet() throws {
        let product = Product(id: 7, name: "Milch", price: 1.79, layoutCode: "310/1/1/1",
                              availability: .unavailable, availabilityReason: .discontinued)
        let data = try JSONEncoder().encode(product)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["availability"] as? String, "UNAVAILABLE")
        XCTAssertEqual(object["availabilityReason"] as? String, "DISCONTINUED")
        XCTAssertEqual(try JSONDecoder().decode(Product.self, from: data), product)
    }
}
