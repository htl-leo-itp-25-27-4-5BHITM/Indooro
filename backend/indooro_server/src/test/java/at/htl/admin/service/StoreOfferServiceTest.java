package at.htl.admin.service;

import at.htl.admin.dto.OfferDtos.MobileOffer;
import at.htl.admin.dto.OfferDtos.OfferRequest;
import at.htl.admin.dto.OfferDtos.OfferResponse;
import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.admin.service.OfferTestFixtures.FakeCatalog;
import at.htl.admin.service.OfferTestFixtures.FakePersistence;
import at.htl.admin.service.OfferTestFixtures.FakeStores;
import at.htl.admin.service.OfferTestFixtures.RecordingAudit;
import at.htl.model.Product;
import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiException;
import jakarta.ws.rs.NotFoundException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.UUID;

import static at.htl.admin.service.OfferTestFixtures.layoutOf;
import static at.htl.admin.service.OfferTestFixtures.product;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class StoreOfferServiceTest {

    static final UUID STORE = UUID.fromString("11111111-1111-1111-1111-111111111111");
    static final UUID OTHER_STORE = UUID.fromString("22222222-2222-2222-2222-222222222222");

    FakePersistence persistence;
    FakeCatalog catalog;
    FakeStores stores;
    RecordingAudit audit;
    StoreOfferService service;

    @BeforeEach
    void setUp() {
        persistence = new FakePersistence();
        catalog = new FakeCatalog();
        stores = new FakeStores();
        audit = new RecordingAudit();
        stores.stores.put(STORE, new OfferStoreContext.StoreInfo(STORE, "S1", true, true));
        stores.stores.put(OTHER_STORE, new OfferStoreContext.StoreInfo(OTHER_STORE, "S2", true, true));
        // Monday 2026-12-07, 10:00 Vienna
        service = new StoreOfferService(persistence, catalog, stores, audit,
                Clock.fixed(Instant.parse("2026-12-07T09:00:00Z"), ZoneOffset.UTC));
        catalog.put("S1", product(17, "Milch", 1.99, "120/1/1/1", "K17"));
    }

    static OfferRequest request(int productId, String price, String from, String to, String placement, Boolean routeStop) {
        return new OfferRequest(productId, "Wochenangebot", price, from, to, placement, routeStop);
    }

    static OfferRequest week(int productId) {
        return request(productId, "1.49", "2026-12-07", "2026-12-13", null, null);
    }

    static ApiException refused(Runnable action) {
        return assertThrows(ApiException.class, action::run);
    }

    // ------------------------------------------------------------- manage offers

    @Test
    void storeManagerCreatesAnOfferAndAuditsIt() {
        OfferResponse created = service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", null, null));

        assertEquals("VALID", created.state());
        assertEquals("ACTIVE", created.status());
        assertEquals(new BigDecimal("1.49"), created.offerPrice());
        assertEquals("Milch", created.productName());
        assertEquals(1.99, created.regularPrice());
        assertEquals("K17", created.productKey());
        assertTrue(created.warnings().isEmpty());
        assertEquals(1, audit.entries.size());
        assertEquals("OFFER", audit.entries.get(0).entityType());
        assertEquals("CREATE", audit.entries.get(0).action());
        assertEquals(created.id(), audit.entries.get(0).entityId());
        // The product document is never touched: the fake catalogue has no write method at all.
        assertEquals(1.99, catalog.products.get("S1:17").getPrice());
        assertEquals(1, persistence.locks);
    }

    @Test
    void periodErrors() {
        for (String[] period : new String[][]{
                {"2026-12-13", "2026-12-07"}, {"2026-12-07", "2028-01-10"}, {"2026-11-01", "2026-12-06"}, {null, "2026-12-07"}}) {
            ApiException error = refused(() -> service.create(STORE, request(17, "1.49", period[0], period[1], null, null)));
            assertEquals(ApiErrorCode.OFFER_PERIOD_INVALID, error.code());
            assertEquals(400, error.getResponse().getStatus());
        }
        assertTrue(persistence.rows.isEmpty());
        assertTrue(audit.entries.isEmpty());
    }

    @Test
    void priceAndLabelErrors() {
        for (String price : new String[]{"0", "1.499", "100000"}) {
            assertEquals(ApiErrorCode.OFFER_PRICE_INVALID,
                    refused(() -> service.create(STORE, request(17, price, "2026-12-07", "2026-12-13", null, null))).code());
        }
        OfferRequest longLabel = new OfferRequest(17, "x".repeat(81), "1.49", "2026-12-07", "2026-12-13", null, null);
        assertEquals(ApiErrorCode.OFFER_LABEL_INVALID, refused(() -> service.create(STORE, longLabel)).code());
        assertTrue(persistence.rows.isEmpty());
    }

    @Test
    void unknownProductAndProductOfAnotherStoreDoNotCount() {
        catalog.put("S2", product(999, "Fremd", 1.0, "120/1/1/1", null));
        assertEquals(ApiErrorCode.OFFER_PRODUCT_UNKNOWN, refused(() -> service.create(STORE, week(999))).code());
        assertEquals(ApiErrorCode.OFFER_PRODUCT_UNKNOWN,
                refused(() -> service.create(STORE, new OfferRequest(null, "A", "1.49", "2026-12-07", "2026-12-13", null, null))).code());
    }

    @Test
    void unknownStoreIs404() {
        assertThrows(NotFoundException.class, () -> service.create(UUID.randomUUID(), week(17)));
        assertThrows(NotFoundException.class, () -> service.list(UUID.randomUUID(), "all", 0, 50));
    }

    @Test
    void offerOfAnotherStoreIs404AndUnchanged() {
        catalog.put("S2", product(17, "Milch S2", 2.0, "120/1/1/1", null));
        OfferResponse other = service.create(OTHER_STORE, week(17));

        assertThrows(NotFoundException.class, () -> service.update(STORE, other.id(), week(17)));
        assertThrows(NotFoundException.class, () -> service.withdraw(STORE, other.id()));
        assertEquals(OfferStatus.ACTIVE, persistence.rows.get(0).status);
        assertEquals(1, audit.entries.size());
    }

    @Test
    void withdrawTwiceWritesOneAuditEntry() {
        OfferResponse created = service.create(STORE, week(17));

        OfferResponse first = service.withdraw(STORE, created.id());
        OfferResponse second = service.withdraw(STORE, created.id());

        assertEquals("WITHDRAWN", first.status());
        assertEquals("WITHDRAWN", first.state());
        assertEquals("WITHDRAWN", second.state());
        assertEquals(List.of("CREATE", "WITHDRAW"), audit.entries.stream().map(e -> e.action()).toList());
        assertTrue(service.listForMobile(STORE).offers().isEmpty());
    }

    @Test
    void updateWritesAuditWithBeforeAndAfter() {
        OfferResponse created = service.create(STORE, week(17));

        OfferResponse updated = service.update(STORE, created.id(),
                request(17, "1.29", "2026-12-08", "2026-12-12", null, null));

        assertEquals(new BigDecimal("1.29"), updated.offerPrice());
        RecordingAudit.Entry entry = audit.entries.get(1);
        assertEquals("UPDATE", entry.action());
        assertNotNull(entry.before());
        assertNotNull(entry.after());
    }

    @Test
    void withdrawnOfferCannotBeUpdated() {
        OfferResponse created = service.create(STORE, week(17));
        service.withdraw(STORE, created.id());
        ApiException error = refused(() -> service.update(STORE, created.id(), week(17)));
        assertEquals(409, error.getResponse().getStatus());
    }

    @Test
    void catalogDownIs503() {
        catalog.down = true;
        ApiException error = refused(() -> service.create(STORE, week(17)));
        assertEquals(503, error.getResponse().getStatus());
    }

    // ------------------------------------------------------------- overlap

    @Test
    void overlappingPeriodIs409NamingTheOtherOffer() {
        OfferResponse first = service.create(STORE, week(17));

        ApiException error = refused(() -> service.create(STORE,
                request(17, "1.39", "2026-12-13", "2026-12-20", null, null)));

        assertEquals(ApiErrorCode.OFFER_OVERLAP, error.code());
        assertEquals(409, error.getResponse().getStatus());
        assertTrue(error.getMessage().contains(first.id().toString()));
        assertTrue(error.getMessage().contains("2026-12-07"));
        assertTrue(error.getMessage().contains("2026-12-13"));
        assertEquals(1, persistence.rows.size());
    }

    @Test
    void adjacentPeriodIsCreated() {
        service.create(STORE, week(17));
        OfferResponse next = service.create(STORE, request(17, "1.39", "2026-12-14", "2026-12-20", null, null));
        assertEquals("UPCOMING", next.state());
    }

    @Test
    void withdrawnOfferDoesNotBlock() {
        OfferResponse first = service.create(STORE, week(17));
        service.withdraw(STORE, first.id());
        assertNotNull(service.create(STORE, week(17)));
    }

    @Test
    void updateIgnoresItself() {
        OfferResponse first = service.create(STORE, week(17));
        OfferResponse shorter = service.update(STORE, first.id(), request(17, "1.49", "2026-12-08", "2026-12-10", null, null));
        assertEquals(LocalDate.parse("2026-12-10"), shorter.validTo());
    }

    @Test
    void sameProductIdInAnotherStoreDoesNotOverlap() {
        catalog.put("S2", product(17, "Milch", 2.0, "120/1/1/1", null));
        service.create(STORE, week(17));
        assertNotNull(service.create(OTHER_STORE, week(17)));
    }

    // ------------------------------------------------------------- state and filter

    @Test
    void filterByState() {
        catalog.put("S1", product(18, "Butter", 3.0, "120/1/1/1", null));
        catalog.put("S1", product(19, "Käse", 3.0, "120/1/1/1", null));
        service.create(STORE, week(17));
        service.create(STORE, request(18, "2.00", "2026-12-14", "2026-12-20", null, null));
        // already over: only reachable through storage (create refuses a period before today)
        StoreOfferEntity expired = new StoreOfferEntity();
        expired.storeId = STORE;
        expired.productId = 19;
        expired.label = "Alt";
        expired.offerPrice = new BigDecimal("2.00");
        expired.validFrom = LocalDate.parse("2026-11-01");
        expired.validTo = LocalDate.parse("2026-11-07");
        persistence.save(expired);

        assertEquals(1, service.list(STORE, "upcoming", 0, 50).content().size());
        assertEquals("UPCOMING", service.list(STORE, "upcoming", 0, 50).content().get(0).state());
        assertEquals(1, service.list(STORE, "valid", 0, 50).totalElements());
        assertEquals(1, service.list(STORE, "expired", 0, 50).totalElements());
        assertEquals(0, service.list(STORE, "withdrawn", 0, 50).totalElements());
        assertEquals(3, service.list(STORE, "all", 0, 50).totalElements());
        assertEquals(3, service.list(STORE, null, 0, 50).content().size());
        // sorted by validTo ascending
        assertEquals("EXPIRED", service.list(STORE, "all", 0, 50).content().get(0).state());
        assertEquals(400, refused(() -> service.list(STORE, "nonsense", 0, 50)).getResponse().getStatus());
    }

    @Test
    void pagingClampsSize() {
        service.create(STORE, week(17));
        assertEquals(100, service.list(STORE, "all", 0, 5000).size());
        assertEquals(1, service.list(STORE, "all", 0, 0).size());
        assertEquals(0, service.list(STORE, "all", -3, 10).page());
    }

    // ------------------------------------------------------------- placement

    @Test
    void placementOnAnEndCapResolvesToThatShelf() {
        stores.layouts.put(STORE, layoutOf("s-1", "120/1", "s-9", "520/2"));

        OfferResponse created = service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", "520/2/1/1", true));

        assertEquals("520/2/1/1", created.placementLayoutCode());
        assertTrue(created.routeStop());
        assertTrue(created.warnings().isEmpty());
        MobileOffer mobile = service.listForMobile(STORE).offers().get(0);
        assertEquals("s-9", mobile.placement().shelfElementId());
        assertEquals("520/2/1/1", mobile.placement().layoutCode());
        assertTrue(mobile.routeStop());
    }

    @Test
    void placementWithoutShelfIsRefused() {
        stores.layouts.put(STORE, layoutOf("s-1", "120/1", "s-3", "310"));
        for (String code : new String[]{"777/1/1/1", "31/1/1/1"}) {
            ApiException error = refused(() -> service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", code, null)));
            assertEquals(ApiErrorCode.PLACEMENT_NO_SHELF, error.code());
            assertEquals(400, error.getResponse().getStatus());
        }
        assertTrue(persistence.rows.isEmpty());
    }

    @Test
    void noActiveLayoutRefusesPlacementButNotPlainOffers() {
        ApiException error = refused(() -> service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", "520/2/1/1", null)));
        assertEquals(ApiErrorCode.NO_ACTIVE_LAYOUT, error.code());
        assertNotNull(service.create(STORE, week(17)));
    }

    @Test
    void routeStopNeedsAResolvablePlace() {
        // no layout at all: neither placement nor product code resolves
        assertEquals(ApiErrorCode.PLACEMENT_NO_SHELF,
                refused(() -> service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", null, true))).code());
        // product code resolves at its own shelf
        stores.layouts.put(STORE, layoutOf("s-1", "120/1"));
        assertTrue(service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", null, true)).routeStop());
    }

    @Test
    void layoutChangesLaterGiveWarningAndMobileNullPlacement() {
        stores.layouts.put(STORE, layoutOf("s-9", "520/2", "s-1", "120/1"));
        service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", "520/2/1/1", true));
        catalog.put("S1", product(18, "Butter", 3.0, "120/1/1/1", null));
        service.create(STORE, request(18, "2.00", "2026-12-07", "2026-12-13", null, true));

        stores.layouts.put(STORE, layoutOf("s-1", "120/1"));

        List<OfferResponse> admin = service.list(STORE, "all", 0, 50).content();
        OfferResponse moved = admin.stream().filter(o -> o.productId() == 17).findFirst().orElseThrow();
        OfferResponse own = admin.stream().filter(o -> o.productId() == 18).findFirst().orElseThrow();
        assertTrue(moved.warnings().contains("PLACEMENT_NO_SHELF"));
        assertFalse(own.warnings().contains("PLACEMENT_NO_SHELF"));
        MobileOffer mobileMoved = service.listForMobile(STORE).offers().stream()
                .filter(o -> o.productId() == 17).findFirst().orElseThrow();
        assertNull(mobileMoved.placement());
        assertFalse(mobileMoved.routeStop());
    }

    // ------------------------------------------------------------- mobile

    @Test
    void mobileListsOnlyValidOffers() {
        catalog.put("S1", product(18, "Butter", 3.0, "120/1/1/1", null));
        catalog.put("S1", product(19, "Käse", 3.0, "120/1/1/1", null));
        catalog.put("S1", product(20, "Brot", 3.0, "120/1/1/1", null));
        service.create(STORE, week(17));
        service.create(STORE, request(18, "2.00", "2026-12-14", "2026-12-20", null, null));
        OfferResponse withdrawn = service.create(STORE, week(19));
        service.withdraw(STORE, withdrawn.id());
        StoreOfferEntity expired = new StoreOfferEntity();
        expired.storeId = STORE;
        expired.productId = 20;
        expired.label = "Alt";
        expired.offerPrice = new BigDecimal("2.00");
        expired.validFrom = LocalDate.parse("2026-11-01");
        expired.validTo = LocalDate.parse("2026-11-07");
        persistence.save(expired);

        var response = service.listForMobile(STORE);

        assertEquals(1, response.offers().size());
        assertEquals(17, response.offers().get(0).productId());
        assertEquals(LocalDate.parse("2026-12-07"), response.date());
        assertEquals("Milch", response.offers().get(0).productName());
        assertEquals(1.99, response.offers().get(0).regularPrice());
    }

    @Test
    void removedProductIsHiddenFromShoppersAndWarnedForStaff() {
        service.create(STORE, week(17));
        catalog.products.remove("S1:17");

        assertTrue(service.listForMobile(STORE).offers().isEmpty());
        OfferResponse admin = service.list(STORE, "all", 0, 50).content().get(0);
        assertTrue(admin.warnings().contains("PRODUCT_MISSING"));
        assertNull(admin.productName());
        assertNull(admin.regularPrice());
    }

    @Test
    void reusedIdWithAnotherKeyIsHidden() {
        service.create(STORE, week(17));
        catalog.put("S1", product(17, "Anderer Artikel", 1.99, "120/1/1/1", "L17"));

        assertTrue(service.listForMobile(STORE).offers().isEmpty());
        assertTrue(service.list(STORE, "all", 0, 50).content().get(0).warnings().contains("PRODUCT_MISSING"));
    }

    @Test
    void offerWithoutStoredKeyMatchesAnyProductWithThatId() {
        catalog.put("S1", product(21, "Tee", 2.5, "120/1/1/1", null));
        service.create(STORE, week(21));
        catalog.put("S1", product(21, "Tee", 2.5, "120/1/1/1", "NEWKEY"));
        assertEquals(1, service.listForMobile(STORE).offers().size());
    }

    @Test
    void reImportKeepsTheOfferAndMovesTheRegularPlace() {
        stores.layouts.put(STORE, layoutOf("s-1", "120/1", "s-2", "130/1"));
        service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", null, true));
        assertEquals("s-1", service.listForMobile(STORE).offers().get(0).placement().shelfElementId());

        catalog.put("S1", product(17, "Milch", 1.99, "130/1/1/1", "K17"));

        assertEquals("s-2", service.listForMobile(STORE).offers().get(0).placement().shelfElementId());
    }

    @Test
    void storeMustBeActiveAndReleased() {
        UUID unreleased = UUID.randomUUID();
        UUID inactive = UUID.randomUUID();
        stores.stores.put(unreleased, new OfferStoreContext.StoreInfo(unreleased, "S3", true, false));
        stores.stores.put(inactive, new OfferStoreContext.StoreInfo(inactive, "S4", false, true));
        assertThrows(NotFoundException.class, () -> service.listForMobile(unreleased));
        assertThrows(NotFoundException.class, () -> service.listForMobile(inactive));
        assertThrows(NotFoundException.class, () -> service.listForMobile(UUID.randomUUID()));
    }

    @Test
    void catalogDownAnswers503WithoutPartialList() {
        service.create(STORE, week(17));
        catalog.down = true;
        ApiException error = refused(() -> service.listForMobile(STORE));
        assertEquals(503, error.getResponse().getStatus());
    }

    @Test
    void noOffersMeansNoCatalogRequest() {
        assertTrue(service.listForMobile(STORE).offers().isEmpty());
        assertEquals(0, catalog.calls);
    }

    @Test
    void mobileListIsCappedAt200SortedByValidToThenName() {
        for (int i = 1; i <= 205; i++) {
            catalog.put("S1", product(1000 + i, "P" + String.format("%03d", 206 - i), 5.0, "120/1/1/1", null));
            StoreOfferEntity offer = new StoreOfferEntity();
            offer.storeId = STORE;
            offer.productId = 1000 + i;
            offer.label = "L";
            offer.offerPrice = new BigDecimal("1.00");
            offer.validFrom = LocalDate.parse("2026-12-01");
            offer.validTo = LocalDate.parse(i <= 2 ? "2026-12-08" : "2026-12-13");
            persistence.save(offer);
        }

        var offers = service.listForMobile(STORE).offers();

        assertEquals(200, offers.size());
        assertEquals(LocalDate.parse("2026-12-08"), offers.get(0).validTo());
        assertTrue(offers.get(0).productName().compareTo(offers.get(1).productName()) < 0);
        assertEquals(LocalDate.parse("2026-12-13"), offers.get(2).validTo());
        assertTrue(offers.get(2).productName().compareTo(offers.get(3).productName()) < 0);
    }

    // ------------------------------------------------------------- warnings and hook

    @Test
    void notCheaperIsAWarningNotAnError() {
        OfferResponse created = service.create(STORE, request(17, "1.99", "2026-12-07", "2026-12-13", null, null));
        assertEquals(List.of("OFFER_NOT_CHEAPER"), created.warnings());
        assertEquals(List.of("OFFER_NOT_CHEAPER"), service.list(STORE, "all", 0, 50).content().get(0).warnings());
        assertEquals(1, service.listForMobile(STORE).offers().size());
    }

    @Test
    void isOfferableIsTheEp44Hook() {
        Product any = product(1, "x", 1.0, "1/1", null);
        assertTrue(service.isOfferable(any));
        any.setAvailability("UNAVAILABLE");
        assertFalse(service.isOfferable(any));
        any.setAvailability("RELOCATED");
        assertTrue(service.isOfferable(any));
    }

    @Test
    void unavailableProductIsNotShownToShoppersButStaffStillSeeTheOffer() {
        service.create(STORE, week(17));
        catalog.products.get("S1:17").setAvailability("UNAVAILABLE");
        assertTrue(service.listForMobile(STORE).offers().isEmpty());
        assertEquals(1, service.list(STORE, "all", 0, 50).content().size());
    }

    @Test
    void relocatedProductUsesTheTemporaryShelfUnlessTheOfferHasItsOwnPlacement() {
        stores.layouts.put(STORE, layoutOf("s-1", "120/1", "s-2", "130/1", "s-9", "520/2"));
        service.create(STORE, request(17, "1.49", "2026-12-07", "2026-12-13", null, true));
        Product moved = catalog.products.get("S1:17");
        moved.setAvailability("RELOCATED");
        moved.setRelocatedLayoutCode("130/1/1/1");
        assertEquals("s-2", service.listForMobile(STORE).offers().get(0).placement().shelfElementId());

        OfferResponse own = service.list(STORE, "all", 0, 50).content().get(0);
        service.update(STORE, own.id(), request(17, "1.49", "2026-12-07", "2026-12-13", "520/2/1/1", true));
        assertEquals("s-9", service.listForMobile(STORE).offers().get(0).placement().shelfElementId());
    }
}
