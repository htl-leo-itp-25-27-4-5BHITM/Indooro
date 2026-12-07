import XCTest
@testable import IndooroModels

/// Wire examples follow `MobileOffersResponse` in api/openapi/indooro-mobile.yaml (EP-45).
final class StoreOfferDecodingTests: XCTestCase {
    static let storeID = "3f2b8c1e-5d6a-4c7b-9e8f-0a1b2c3d4e5f"

    static func offerJSON(
        id: String = "9b2f6c52-1a3d-4e8b-8c7a-5d4e3f2a1b0c",
        label: String = "Wochenaktion",
        productName: String = "Butter 250 g",
        regularPrice: String = "2.49",
        offerPrice: String = "1.79",
        validTo: String = "\"2026-12-12\"",
        placement: String = #"{"layoutCode":"330/2/1/1","shelfElementId":"17"}"#,
        routeStop: String = "true",
        extra: String = ""
    ) -> String {
        """
        {"id":"\(id)","productId":42,"productKey":"BUT-250","productName":"\(productName)",
         "regularPrice":\(regularPrice),"offerPrice":\(offerPrice),"label":"\(label)",
         "validTo":\(validTo),"placement":\(placement),"routeStop":\(routeStop)\(extra)}
        """
    }

    static func responseData(_ offers: [String], date: String = "2026-12-06") -> Data {
        Data("""
        {"storeId":"\(storeID)","date":"\(date)","offers":[\(offers.joined(separator: ","))]}
        """.utf8)
    }

    func testValidOfferWithPlaceIsDecodedWithAllFields() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([Self.offerJSON()]))
        XCTAssertEqual(response.storeId, Self.storeID)
        XCTAssertEqual(response.date, "2026-12-06")
        XCTAssertEqual(response.droppedCount, 0)
        let offer = try XCTUnwrap(response.offers.first)
        XCTAssertEqual(response.offers.count, 1)
        XCTAssertEqual(offer.id, "9b2f6c52-1a3d-4e8b-8c7a-5d4e3f2a1b0c")
        XCTAssertEqual(offer.label, "Wochenaktion")
        XCTAssertEqual(offer.productName, "Butter 250 g")
        XCTAssertEqual(offer.regularPrice, 2.49)
        XCTAssertEqual(offer.offerPrice, 1.79)
        XCTAssertEqual(offer.validTo, "2026-12-12")
        XCTAssertEqual(offer.placement, OfferPlacement(layoutCode: "330/2/1/1", shelfElementId: "17"))
        XCTAssertTrue(offer.routeStop)
    }

    func testImpossibleDateDropsOnlyThatOffer() throws {
        let data = Self.responseData([
            Self.offerJSON(id: "a", validTo: "\"2026-02-30\""),
            Self.offerJSON(id: "b"),
        ])
        let response = try StoreOffersResponse.decode(from: data)
        XCTAssertEqual(response.offers.map(\.id), ["b"])
        XCTAssertEqual(response.droppedCount, 1)
    }

    func testMalformedDateFormsAreDropped() throws {
        for bad in ["\"2026-12-12T00:00:00Z\"", "\"12.12.2026\"", "\"2026-1-2\"", "null", "20261212", "\"\""] {
            let response = try StoreOffersResponse.decode(from: Self.responseData([Self.offerJSON(validTo: bad)]))
            XCTAssertTrue(response.offers.isEmpty, bad)
            XCTAssertEqual(response.droppedCount, 1, bad)
        }
    }

    func testLeapDayIsAcceptedOnlyInLeapYears() throws {
        let ok = try StoreOffersResponse.decode(from: Self.responseData([Self.offerJSON(validTo: "\"2028-02-29\"")]))
        XCTAssertEqual(ok.offers.count, 1)
        let bad = try StoreOffersResponse.decode(from: Self.responseData([Self.offerJSON(validTo: "\"2027-02-29\"")]))
        XCTAssertEqual(bad.droppedCount, 1)
    }

    func testBadOfferPriceDropsTheOffer() throws {
        for bad in ["0", "-1.5", "null", "\"abc\"", "\"\"", "true", "[]"] {
            let response = try StoreOffersResponse.decode(from: Self.responseData([Self.offerJSON(offerPrice: bad)]))
            XCTAssertTrue(response.offers.isEmpty, bad)
            XCTAssertEqual(response.droppedCount, 1, bad)
        }
    }

    func testMissingOfferPriceDropsTheOffer() throws {
        let json = #"{"id":"x","productName":"Butter","label":"A","validTo":"2026-12-12","routeStop":true}"#
        let response = try StoreOffersResponse.decode(from: Self.responseData([json]))
        XCTAssertEqual(response.droppedCount, 1)
    }

    func testDecimalStringPriceIsAccepted() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(regularPrice: "\"2.49\"", offerPrice: "\"1.79\""),
        ]))
        XCTAssertEqual(response.offers.first?.offerPrice, 1.79)
        XCTAssertEqual(response.offers.first?.regularPrice, 2.49)
    }

    func testBlankLabelOrProductNameDropsTheOffer() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(id: "a", label: "   "),
            Self.offerJSON(id: "b", productName: ""),
            Self.offerJSON(id: "c"),
        ]))
        XCTAssertEqual(response.offers.map(\.id), ["c"])
        XCTAssertEqual(response.droppedCount, 2)
    }

    func testUnknownKeysAreIgnoredAndOptionalFieldsMayBeMissing() throws {
        let json = """
        {"id":"o1","productName":"Butter 250 g","offerPrice":1.79,"label":"Wochenaktion",
         "validTo":"2026-12-12","routeStop":false,"badge":"NEU"}
        """
        let response = try StoreOffersResponse.decode(from: Self.responseData([json]))
        let offer = try XCTUnwrap(response.offers.first)
        XCTAssertNil(offer.regularPrice)
        XCTAssertNil(offer.placement)
        XCTAssertFalse(offer.routeStop)
        XCTAssertEqual(response.droppedCount, 0)
    }

    func testNullPlacementAndNullRegularPriceAreAccepted() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(regularPrice: "null", placement: "null", routeStop: "false"),
        ]))
        let offer = try XCTUnwrap(response.offers.first)
        XCTAssertNil(offer.regularPrice)
        XCTAssertNil(offer.placement)
    }

    func testNumericShelfElementIdIsKeptAsOpaqueString() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(placement: #"{"layoutCode":"330/2/1/1","shelfElementId":17}"#),
        ]))
        XCTAssertEqual(response.offers.first?.placement?.shelfElementId, "17")
    }

    func testAtMost200OffersAreRead() throws {
        let offers = (0..<201).map { Self.offerJSON(id: "id-\($0)") }
        let response = try StoreOffersResponse.decode(from: Self.responseData(offers))
        XCTAssertEqual(response.offers.count, 200)
        XCTAssertEqual(response.offers.last?.id, "id-199")
    }

    func testServerOrderIsKept() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(id: "b"), Self.offerJSON(id: "a"),
        ]))
        XCTAssertEqual(response.offers.map(\.id), ["b", "a"])
    }

    func testMarkupInTextIsKeptAsPlainCharacters() throws {
        let response = try StoreOffersResponse.decode(from: Self.responseData([
            Self.offerJSON(label: "<b>Aktion</b> **neu**"),
        ]))
        XCTAssertEqual(response.offers.first?.label, "<b>Aktion</b> **neu**")
        let text = OfferTexts.accessibilityLabel(for: try XCTUnwrap(response.offers.first))
        XCTAssertTrue(text.hasPrefix("<b>Aktion</b> **neu**, "), text)
    }

    func testMissingOffersArrayFailsTheResponse() {
        XCTAssertThrowsError(try StoreOffersResponse.decode(from: Data(#"{"storeId":"s","date":"2026-12-06"}"#.utf8)))
    }

    func testBadResponseDateFailsTheResponse() {
        XCTAssertThrowsError(try StoreOffersResponse.decode(from: Self.responseData([], date: "2026-13-01")))
    }
}
