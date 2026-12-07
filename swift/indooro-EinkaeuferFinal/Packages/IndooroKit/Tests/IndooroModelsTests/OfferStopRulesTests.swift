import XCTest
@testable import IndooroModels

final class OfferStopRulesTests: XCTestCase {
    static func shelf(id: Int64, category: String, meter: Int) throws -> LayoutElement {
        let json = #"{"id":\#(id),"type":"shelf","x":1,"y":1,"width":2,"height":1,"category":"\#(category)","meter":\#(meter)}"#
        return try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))
    }

    static func offer(
        id: String = "o1",
        routeStop: Bool = true,
        placement: OfferPlacement? = OfferPlacement(layoutCode: "330/2/1/1", shelfElementId: "17")
    ) -> StoreOffer {
        StoreOffer(
            id: id, productID: 42, productName: "Butter 250 g", regularPrice: 2.49, offerPrice: 1.79,
            label: "Wochenaktion", validTo: "2026-12-12", placement: placement, routeStop: routeStop
        )
    }

    static func list(with items: [ShoppingListItem] = []) -> ShoppingList {
        var list = ShoppingList(name: "Test")
        list.items = items
        return list
    }

    static func offerItem(_ id: String, status: ShoppingListItemStatus = .open) -> ShoppingListItem {
        var item = ShoppingListItem(offer: offer(id: id), now: Date(timeIntervalSince1970: 0))
        item.status = status
        return item
    }

    func shelves() throws -> [LayoutElement] {
        [try Self.shelf(id: 5, category: "310", meter: 1), try Self.shelf(id: 17, category: "330", meter: 2)]
    }

    func testOfferedWithResolvablePlacementAndEmptyList() throws {
        let decision = OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: Self.list())
        XCTAssertEqual(decision, .offered)
    }

    func testRouteStopFalseIsInformationOnly() throws {
        let decision = OfferStopRules.canBeStop(Self.offer(routeStop: false), shelves: try shelves(), list: Self.list())
        XCTAssertEqual(decision, .notOffered(.noRouteStop))
    }

    func testMissingPlacementIsInformationOnly() throws {
        let decision = OfferStopRules.canBeStop(Self.offer(placement: nil), shelves: try shelves(), list: Self.list())
        XCTAssertEqual(decision, .notOffered(.noRouteStop))
    }

    func testPlaceNotInLayoutWhenElementIdIsUnknown() throws {
        let offer = Self.offer(placement: OfferPlacement(layoutCode: "330/2/1/1", shelfElementId: "99"))
        XCTAssertEqual(OfferStopRules.canBeStop(offer, shelves: try shelves(), list: Self.list()), .notOffered(.placeNotInLayout))
    }

    func testPlaceNotInLayoutWhenCodeDoesNotMatchTheElement() throws {
        let offer = Self.offer(placement: OfferPlacement(layoutCode: "310/1/1/1", shelfElementId: "17"))
        XCTAssertEqual(OfferStopRules.canBeStop(offer, shelves: try shelves(), list: Self.list()), .notOffered(.placeNotInLayout))
    }

    func testPlaceNotInLayoutWithEmptyLayout() {
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: [], list: Self.list()), .notOffered(.placeNotInLayout))
    }

    func testAlreadyAddedWhenOpenItemHasSameOfferID() throws {
        let list = Self.list(with: [Self.offerItem("o1")])
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: list), .alreadyAdded)
    }

    func testDoneOrSkippedItemAllowsAddingAgain() throws {
        for status in [ShoppingListItemStatus.done, .missing] {
            let list = Self.list(with: [Self.offerItem("o1", status: status)])
            XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: list), .offered, "\(status)")
        }
    }

    func testLimitOfFiveOpenOfferItems() throws {
        let five = (1...5).map { Self.offerItem("x\($0)") }
        XCTAssertEqual(OfferStopRules.maxOpenOfferItems, 5)
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: Self.list(with: five)), .limitReached)
        let four = Array(five.prefix(4))
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: Self.list(with: four)), .offered)
    }

    func testDoneOfferItemsDoNotCountForTheLimit() throws {
        let items = (1...5).map { Self.offerItem("x\($0)", status: .done) }
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: Self.list(with: items)), .offered)
    }

    func testAlreadyAddedWinsOverLimit() throws {
        let items = [Self.offerItem("o1")] + (2...5).map { Self.offerItem("x\($0)") }
        XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: try shelves(), list: Self.list(with: items)), .alreadyAdded)
    }

    func testDecisionIsDeterministic() throws {
        let shelves = try shelves()
        let list = Self.list(with: [Self.offerItem("x1")])
        let first = OfferStopRules.canBeStop(Self.offer(), shelves: shelves, list: list)
        for _ in 0..<20 {
            XCTAssertEqual(OfferStopRules.canBeStop(Self.offer(), shelves: shelves, list: list), first)
        }
    }
}

final class OfferValidityTests: XCTestCase {
    let vienna = OfferValidity.storeTimeZone

    func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    func testStoreTimeZoneIsVienna() {
        XCTAssertEqual(vienna.identifier, "Europe/Vienna")
    }

    func testLastValidDayAt2330ViennaHasNotEnded() {
        // 2026-12-06 22:30 UTC = 23:30 CET
        XCTAssertFalse(OfferValidity.hasEnded(validTo: "2026-12-06", on: date("2026-12-06T22:30:00Z"), timeZone: vienna))
    }

    func testNextDayHasEnded() {
        // 2026-12-06 23:10 UTC = 2026-12-07 00:10 CET
        XCTAssertTrue(OfferValidity.hasEnded(validTo: "2026-12-06", on: date("2026-12-06T23:10:00Z"), timeZone: vienna))
    }

    func testSummerTimeLastValidDay() {
        // 2026-07-15 21:30 UTC = 23:30 CEST; 22:10 UTC = 00:10 next day
        XCTAssertFalse(OfferValidity.hasEnded(validTo: "2026-07-15", on: date("2026-07-15T21:30:00Z"), timeZone: vienna))
        XCTAssertTrue(OfferValidity.hasEnded(validTo: "2026-07-15", on: date("2026-07-15T22:10:00Z"), timeZone: vienna))
    }

    func testEndedYesterday() {
        XCTAssertTrue(OfferValidity.hasEnded(validTo: "2026-12-05", on: date("2026-12-06T10:00:00Z"), timeZone: vienna))
    }

    func testFutureDateHasNotEnded() {
        XCTAssertFalse(OfferValidity.hasEnded(validTo: "2026-12-12", on: date("2026-12-06T10:00:00Z"), timeZone: vienna))
    }

    func testUnreadableValidToIsNotReportedAsEnded() {
        XCTAssertFalse(OfferValidity.hasEnded(validTo: "garbage", on: date("2026-12-06T10:00:00Z"), timeZone: vienna))
    }

    func testDayStringUsesStoreZone() {
        XCTAssertEqual(OfferValidity.dayString(of: date("2026-12-06T23:10:00Z"), timeZone: vienna), "2026-12-07")
    }

    func testIsRealCalendarDay() {
        XCTAssertTrue(OfferValidity.isRealCalendarDay("2026-12-12"))
        XCTAssertFalse(OfferValidity.isRealCalendarDay("2026-02-30"))
        XCTAssertFalse(OfferValidity.isRealCalendarDay("2026-00-10"))
        XCTAssertFalse(OfferValidity.isRealCalendarDay("2026-12-1"))
    }
}

final class OfferCachePolicyTests: XCTestCase {
    let vienna = OfferValidity.storeTimeZone

    func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testUsableOnSameDayWithinSixHours() {
        let fetched = date("2026-12-06T08:00:00Z")
        XCTAssertTrue(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: fetched, now: date("2026-12-06T13:59:00Z"), timeZone: vienna))
        XCTAssertTrue(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: fetched, now: date("2026-12-06T14:00:00Z"), timeZone: vienna))
    }

    func testNotUsableAfterSixHours() {
        XCTAssertFalse(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: date("2026-12-06T08:00:00Z"), now: date("2026-12-06T14:00:01Z"), timeZone: vienna))
    }

    func testNotUsableOnTheNextDayInVienna() {
        // 2026-12-06 23:10 UTC is already 7 December in Vienna
        XCTAssertFalse(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: date("2026-12-06T22:50:00Z"), now: date("2026-12-06T23:10:00Z"), timeZone: vienna))
    }

    func testUsableLateEveningUtcWhileStillSameDayInVienna() {
        XCTAssertTrue(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: date("2026-12-06T21:00:00Z"), now: date("2026-12-06T22:30:00Z"), timeZone: vienna))
    }

    func testNotUsableWhenFetchedInTheFuture() {
        XCTAssertFalse(OfferCachePolicy.isUsable(responseDate: "2026-12-06", fetchedAt: date("2026-12-06T12:00:00Z"), now: date("2026-12-06T08:00:00Z"), timeZone: vienna))
    }

    func testScheduleThrottlesToTenMinutesPerStore() {
        let t0 = date("2026-12-06T08:00:00Z")
        XCTAssertTrue(OffersSchedule.shouldFetch(lastFetch: nil, now: t0))
        XCTAssertFalse(OffersSchedule.shouldFetch(lastFetch: t0, now: t0.addingTimeInterval(3 * 60)))
        XCTAssertTrue(OffersSchedule.shouldFetch(lastFetch: t0, now: t0.addingTimeInterval(10 * 60)))
        XCTAssertTrue(OffersSchedule.shouldFetch(lastFetch: t0, now: t0.addingTimeInterval(-60)), "clock set back must not block fetching")
    }
}

final class OfferTextsTests: XCTestCase {
    func testAccessibilityLabelMatchesSpec() {
        let offer = OfferStopRulesTests.offer()
        XCTAssertEqual(OfferTexts.accessibilityLabel(for: offer), "Wochenaktion, Butter 250 g, Aktionspreis 1,79 Euro, gültig bis 12.12.2026")
    }

    func testGermanDateAndPriceFormats() {
        XCTAssertEqual(OfferTexts.germanDate("2026-12-12"), "12.12.2026")
        XCTAssertEqual(OfferTexts.untilText("2026-12-12"), "bis 12.12.2026")
        XCTAssertEqual(OfferTexts.priceForSpeech(2.5), "2,50")
    }

    func testStaticTexts() {
        XCTAssertEqual(OfferTexts.sectionTitle, "Aktionen in diesem Markt")
        XCTAssertEqual(OfferTexts.addButton, "Als Stopp hinzufügen")
        XCTAssertEqual(OfferTexts.itemLine(label: "Wochenaktion"), "Aktion: Wochenaktion")
        XCTAssertEqual(OfferTexts.ended, "Aktion beendet")
        XCTAssertEqual(OfferTexts.addButtonAccessibilityLabel(productName: "Butter 250 g"), "Butter 250 g als Stopp zur Liste hinzufügen")
        XCTAssertEqual(OfferTexts.caption(for: .notOffered(.noRouteStop)), "Nur zur Information")
        XCTAssertEqual(OfferTexts.caption(for: .notOffered(.placeNotInLayout)), "Platz in der Karte nicht gefunden")
        XCTAssertEqual(OfferTexts.caption(for: .alreadyAdded), "Schon in der Liste")
        XCTAssertEqual(OfferTexts.caption(for: .limitReached), "Höchstens 5 Aktions-Stopps pro Liste")
        XCTAssertNil(OfferTexts.caption(for: .offered))
        XCTAssertEqual(OfferTexts.placeText(shelfTitle: "Molkerei"), "Aktionsplatz: Molkerei")
    }
}
