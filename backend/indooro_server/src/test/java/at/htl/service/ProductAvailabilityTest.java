package at.htl.service;

import at.htl.model.Product;
import at.htl.service.ProductAvailability.Change;
import at.htl.service.ProductAvailability.ChangeRequest;
import at.htl.service.ProductAvailability.Status;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.function.Predicate;

import static org.junit.jupiter.api.Assertions.*;

class ProductAvailabilityTest {

    private static final Instant NOW = Instant.parse("2026-12-06T10:15:30Z");
    private static final Predicate<String> ANY = code -> true;

    private static Product product(String availability, String reason, String target) {
        Product p = new Product(12, "Milch", 1.2, "310/1/1/1", "id-1", "S1");
        p.setProductKey("04006381333931");
        p.setAvailability(availability);
        p.setAvailabilityReason(reason);
        p.setRelocatedLayoutCode(target);
        return p;
    }

    private static Change validate(String status, String reason, String target) {
        return ProductAvailability.validate(new ChangeRequest(status, reason, target), "310/1/1/1", ANY, NOW);
    }

    @Test
    void statusOfHandlesNullBlankKnownAndUnknownValues() {
        assertEquals(Status.AVAILABLE, ProductAvailability.statusOf(null));
        assertEquals(Status.AVAILABLE, ProductAvailability.statusOf(product(null, null, null)));
        assertEquals(Status.AVAILABLE, ProductAvailability.statusOf(product("  ", null, null)));
        assertEquals(Status.AVAILABLE, ProductAvailability.statusOf(product("AVAILABLE", null, null)));
        assertEquals(Status.UNAVAILABLE, ProductAvailability.statusOf(product("UNAVAILABLE", "OUT_OF_STOCK", null)));
        assertEquals(Status.RELOCATED, ProductAvailability.statusOf(product("RELOCATED", null, "520/2/3/1")));
        assertEquals(Status.AVAILABLE, ProductAvailability.statusOf(product("SOLD", null, null)));
        assertTrue(ProductAvailability.isUnavailable(product("UNAVAILABLE", "DISCONTINUED", null)));
        assertFalse(ProductAvailability.isUnavailable(product("RELOCATED", null, "520/2/3/1")));
    }

    @Test
    void shopperViewOfAvailableProductIsUnchanged() {
        Product plain = product(null, null, null);
        assertSame(plain, ProductAvailability.shopperView(plain));
        assertNull(ProductAvailability.shopperView(null));
    }

    @Test
    void shopperViewOfUnavailableKeepsHomeCodeAndFields() {
        Product unavailable = product("UNAVAILABLE", "OUT_OF_STOCK", null);
        Product view = ProductAvailability.shopperView(unavailable);
        assertEquals("310/1/1/1", view.getLayoutCode());
        assertEquals("UNAVAILABLE", view.getAvailability());
        assertEquals("OUT_OF_STOCK", view.getAvailabilityReason());
    }

    @Test
    void shopperViewOfRelocatedSwapsLayoutCodeAndDoesNotMutateTheInput() {
        Product relocated = product("RELOCATED", null, "520/2/3/1");
        Product view = ProductAvailability.shopperView(relocated);
        assertEquals("520/2/3/1", view.getLayoutCode());
        assertNull(view.getRelocatedLayoutCode());
        assertEquals("RELOCATED", view.getAvailability());
        assertEquals(12, view.getId());
        assertEquals("04006381333931", view.getProductKey());
        assertEquals("S1", view.getStoreCode());
        assertEquals("310/1/1/1", relocated.getLayoutCode());
        assertEquals("520/2/3/1", relocated.getRelocatedLayoutCode());
        assertNotSame(relocated, view);
    }

    @Test
    void shopperViewOfRelocatedWithoutTargetIsAvailableAtHome() {
        Product damaged = product("RELOCATED", null, " ");
        Product view = ProductAvailability.shopperView(damaged);
        assertEquals("310/1/1/1", view.getLayoutCode());
        assertNull(view.getAvailability());
        assertEquals("RELOCATED", damaged.getAvailability());
    }

    @Test
    void shopperViewOfUnknownStatusIsAvailable() {
        Product view = ProductAvailability.shopperView(product("SOLD", "OUT_OF_STOCK", null));
        assertNull(view.getAvailability());
        assertNull(view.getAvailabilityReason());
        assertEquals("310/1/1/1", view.getLayoutCode());
    }

    @Test
    void validUnavailableBuildsPartialDocument() {
        Change change = validate("UNAVAILABLE", "OUT_OF_STOCK", null);
        assertTrue(change.ok());
        assertEquals("UNAVAILABLE", change.partialDocument().get("availability"));
        assertEquals("OUT_OF_STOCK", change.partialDocument().get("availabilityReason"));
        assertNull(change.partialDocument().get("relocatedLayoutCode"));
        assertTrue(change.partialDocument().containsKey("relocatedLayoutCode"));
        assertEquals("2026-12-06T10:15:30Z", change.partialDocument().get("availabilityUpdatedAt"));
        assertEquals(4, change.partialDocument().size());
    }

    @Test
    void validRelocatedBuildsPartialDocument() {
        Change change = validate("relocated", null, " 520/2/3/1 ");
        assertTrue(change.ok());
        assertEquals("RELOCATED", change.partialDocument().get("availability"));
        assertEquals("520/2/3/1", change.partialDocument().get("relocatedLayoutCode"));
        assertNull(change.partialDocument().get("availabilityReason"));
        assertTrue(change.partialDocument().containsKey("availabilityReason"));
    }

    @Test
    void availableClearsAllFourFields() {
        Change change = validate("AVAILABLE", null, null);
        assertTrue(change.ok());
        assertEquals(4, change.partialDocument().size());
        change.partialDocument().values().forEach(org.junit.jupiter.api.Assertions::assertNull);
    }

    @Test
    void everyRefusalHasItsReasonCode() {
        assertEquals("AVAILABILITY_INVALID", validate("SOLD", null, null).reasonCode());
        assertEquals("AVAILABILITY_INVALID", validate(null, null, null).reasonCode());
        assertEquals("REASON_REQUIRED", validate("UNAVAILABLE", null, null).reasonCode());
        assertEquals("REASON_REQUIRED", validate("UNAVAILABLE", "BROKEN", null).reasonCode());
        assertEquals("REASON_NOT_ALLOWED", validate("RELOCATED", "OUT_OF_STOCK", "520/2/3/1").reasonCode());
        assertEquals("REASON_NOT_ALLOWED", validate("AVAILABLE", "OUT_OF_STOCK", null).reasonCode());
        assertEquals("TARGET_REQUIRED", validate("RELOCATED", null, null).reasonCode());
        assertEquals("TARGET_NOT_ALLOWED", validate("UNAVAILABLE", "OUT_OF_STOCK", "520/2/3/1").reasonCode());
        assertEquals("TARGET_NOT_ALLOWED", validate("AVAILABLE", null, "520/2/3/1").reasonCode());
        assertEquals("TARGET_SAME_AS_HOME", validate("RELOCATED", null, "310/1/1/1").reasonCode());
        Change invalidTarget = ProductAvailability.validate(new ChangeRequest("RELOCATED", null, "999/9/9/9"),
                "310/1/1/1", code -> false, NOW);
        assertEquals("TARGET_INVALID", invalidTarget.reasonCode());
        assertFalse(invalidTarget.ok());
        assertNotNull(invalidTarget.germanText());
        assertNull(invalidTarget.partialDocument());
    }

}
