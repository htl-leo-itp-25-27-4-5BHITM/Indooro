package at.htl.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

import org.junit.jupiter.api.Test;

/**
 * Store ids are indexed as {@code UUID.toString()} (lower case). The iOS app sends {@code UUID.uuidString}
 * (upper case); before this normalisation every store-scoped search from the app returned no products.
 */
class OpenSearchStoreIdFilterTest {

    private static final String LOWER = "e68af088-6931-45f7-abb0-c3e6368f6440";

    @Test
    void upperCaseUuidIsLowerCased() {
        assertEquals(LOWER, OpenSearchService.normalizeStoreIdFilter("E68AF088-6931-45F7-ABB0-C3E6368F6440"));
    }

    @Test
    void lowerCaseUuidAndSurroundingBlanksAreKept() {
        assertEquals(LOWER, OpenSearchService.normalizeStoreIdFilter("  " + LOWER + " "));
    }

    @Test
    void blankOrMissingIdMeansNoFilter() {
        assertNull(OpenSearchService.normalizeStoreIdFilter(null));
        assertNull(OpenSearchService.normalizeStoreIdFilter("   "));
    }

    @Test
    void valueThatIsNoUuidIsPassedOnTrimmedAndUnchanged() {
        assertEquals("Not-A-Uuid", OpenSearchService.normalizeStoreIdFilter(" Not-A-Uuid "));
    }
}
