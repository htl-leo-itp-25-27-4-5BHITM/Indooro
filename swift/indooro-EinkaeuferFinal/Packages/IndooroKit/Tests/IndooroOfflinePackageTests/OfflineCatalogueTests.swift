import XCTest
@testable import IndooroOfflinePackage

final class OfflineCatalogueTests: XCTestCase {
    private func products(_ names: [(Int, String)], price: Double? = 2, code: String = "310/1/1/1") -> [OfflineProduct] {
        names.map { OfflineProduct(id: $0.0, name: $0.1, price: price, layoutCode: code) }
    }

    // MARK: decoding

    func testDecodingDropsInvalidProductsAndCounts() throws {
        let data = Fixture.cataloguePart(products: [
            Fixture.product(1, "Butter"),
            ["id": 2, "name": "  ", "price": 1.0, "layoutCode": "1/1"] as [String: Any],
            ["id": 3, "name": "Ohne Code", "price": 1.0, "layoutCode": NSNull()] as [String: Any],
            ["id": "x", "name": "Falsche Id", "price": 1.0, "layoutCode": "1/1"] as [String: Any],
            ["id": 5, "price": 1.0, "layoutCode": "1/1"] as [String: Any],
            Fixture.product(6, "Ohne Preis", price: nil),
        ])
        let part = try OfflineCataloguePart.decode(data)
        XCTAssertEqual(part.products.map(\.id), [1, 6])
        XCTAssertEqual(part.skippedCount, 4)
        XCTAssertEqual(part.withoutPriceCount, 1)
        XCTAssertNil(part.products[1].price)
        XCTAssertFalse(part.truncated)
        XCTAssertEqual(part.storeCode, "S1")
    }

    func testUnknownKeysAreIgnoredAndTruncatedIsRead() throws {
        let data = Fixture.json([
            "storeId": Fixture.storeID.uuidString.lowercased(), "storeCode": NSNull(), "truncated": true, "future": 1,
            "products": [["id": 1, "name": "A", "price": 1, "layoutCode": "1/1", "brand": "x"] as [String: Any]],
        ] as [String: Any])
        let part = try OfflineCataloguePart.decode(data)
        XCTAssertTrue(part.truncated)
        XCTAssertNil(part.storeCode)
        XCTAssertEqual(part.products.count, 1)
    }

    func testNotACatalogueThrows() {
        XCTAssertThrowsError(try OfflineCataloguePart.decode(Data("[]".utf8)))
        XCTAssertThrowsError(try OfflineCataloguePart.decode(Data("{\"products\": 3}".utf8)))
    }

    func testBeaconsDecoding() throws {
        let part = try OfflineBeaconsPart.decode(Fixture.beaconsPart(count: 3))
        XCTAssertEqual(part.beacons.count, 3)
        XCTAssertEqual(part.beacons[0].uuid, "0123456789abcdef0123456789abcdef")
        let withNull = Fixture.json(["storeId": "x", "beacons": [["beaconCode": "B", "uuid": "aa", "major": NSNull(), "minor": NSNull()] as [String: Any]]] as [String: Any])
        XCTAssertNil(try OfflineBeaconsPart.decode(withNull).beacons[0].major)
    }

    // MARK: search

    func testRanking() {
        let search = OfflineCatalogueSearch(products: products([(1, "Butter"), (2, "Vollmilch 1 l"), (3, "Milchschnitte")]))
        XCTAssertEqual(search.search(query: "milch").products.map(\.name), ["Milchschnitte", "Vollmilch 1 l"])
    }

    func testWholeWordBeatsPrefix() {
        let search = OfflineCatalogueSearch(products: products([(1, "Milchschnitte"), (2, "Bio Milch"), (3, "Milch 1 l")]))
        XCTAssertEqual(search.search(query: "milch").products.map(\.id), [2, 3, 1], "whole words by name first, then the prefix match")
    }

    func testUmlautAndSharpS() {
        let search = OfflineCatalogueSearch(products: products([(1, "Süßkartoffel"), (2, "Käse")]))
        XCTAssertEqual(search.search(query: "susskartoffel").products.map(\.id), [1])
        XCTAssertEqual(search.search(query: "SÜSSKARTOFFEL").products.map(\.id), [1])
        XCTAssertEqual(search.search(query: "kase").products.map(\.id), [2])
        XCTAssertEqual(search.search(query: "Käse").products.map(\.id), [2])
    }

    func testCompoundWordNeedsThreeCharacters() {
        let search = OfflineCatalogueSearch(products: products([(1, "Vollmilch"), (2, "Haferdrink")]))
        XCTAssertEqual(search.search(query: "milch").products.map(\.id), [1])
        XCTAssertTrue(search.search(query: "mi").products.isEmpty, "two characters match prefixes only, not substrings")
        XCTAssertEqual(search.search(query: "ha").products.map(\.id), [2])
    }

    func testAllTokensMustMatchAndPunctuationIsIgnored() {
        let search = OfflineCatalogueSearch(products: products([(1, "Bio-Vollmilch 3,5%"), (2, "Bio Butter")]))
        XCTAssertEqual(search.search(query: "bio milch").products.map(\.id), [1])
        XCTAssertEqual(search.search(query: "bio, butter!").products.map(\.id), [2])
    }

    func testEmptyQueryReturnsNothing() {
        let search = OfflineCatalogueSearch(products: products([(1, "Butter")]))
        XCTAssertTrue(search.search(query: "").products.isEmpty)
        XCTAssertTrue(search.search(query: "  \n ").products.isEmpty)
        XCTAssertTrue(search.search(query: "!!!").products.isEmpty)
    }

    func testLimit() {
        let many = products((1...80).map { ($0, "Milch \($0)") })
        let search = OfflineCatalogueSearch(products: many)
        XCTAssertEqual(search.search(query: "milch").products.count, 50, "default limit like the online call")
        XCTAssertEqual(search.search(query: "milch", limit: 5).products.count, 5)
        XCTAssertTrue(search.search(query: "milch", limit: 0).products.isEmpty)
    }

    func testProductsWithoutPriceAreExcludedAndCounted() {
        let list = [OfflineProduct(id: 1, name: "Milch", price: nil, layoutCode: "1/1"),
                    OfflineProduct(id: 2, name: "Milch fettarm", price: 1.2, layoutCode: "1/1")]
        let result = OfflineCatalogueSearch(products: list).search(query: "milch")
        XCTAssertEqual(result.products.map(\.id), [2])
        XCTAssertEqual(result.excludedWithoutPrice, 1)
    }

    func testLayoutCodePrefixLookup() {
        let list = [OfflineProduct(id: 1, name: "A", price: 1, layoutCode: "310/1/1/1"),
                    OfflineProduct(id: 2, name: "B", price: 1, layoutCode: "310/2/1/1"),
                    OfflineProduct(id: 3, name: "C", price: 1, layoutCode: "3100/1/1/1"),
                    OfflineProduct(id: 4, name: "D", price: 1, layoutCode: "310")]
        let search = OfflineCatalogueSearch(products: list)
        XCTAssertEqual(search.products(withLayoutCodePrefixes: ["310"]).products.map(\.id), [1, 2, 4])
        XCTAssertEqual(search.products(withLayoutCodePrefixes: ["310", "3100"]).products.map(\.id), [1, 2, 3, 4])
        XCTAssertTrue(search.products(withLayoutCodePrefixes: []).products.isEmpty)
    }

    func testDeterministicOverShuffledInputs() {
        var generator = SeededGenerator(seed: 42)
        let base = (1...60).map { OfflineProduct(id: $0, name: ["Milch", "Vollmilch", "Milchschnitte", "Bio Milch"][$0 % 4], price: 1, layoutCode: "1/\($0)") }
        let expected = OfflineCatalogueSearch(products: base).search(query: "milch").products
        for _ in 0..<1000 {
            let shuffled = base.shuffled(using: &generator)
            XCTAssertEqual(OfflineCatalogueSearch(products: shuffled).search(query: "milch").products, expected)
        }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
