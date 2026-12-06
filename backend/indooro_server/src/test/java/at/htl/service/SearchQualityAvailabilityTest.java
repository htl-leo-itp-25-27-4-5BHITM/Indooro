package at.htl.service;

import org.junit.jupiter.api.Test;
import org.opentest4j.AssertionFailedError;
import org.opentest4j.TestAbortedException;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Scenario "OpenSearch is not reachable": skipped locally, failing in CI (decision of SearchQualityTest, no socket). */
class SearchQualityAvailabilityTest {

    @Test
    void unreachableInCiFailsAndNamesTheCiJob() {
        AssertionFailedError error = assertThrows(AssertionFailedError.class,
                () -> SearchQualityTest.decideAvailability(false, "true"));
        assertTrue(error.getMessage().contains("must not be skipped in CI"), error.getMessage());
        assertThrows(AssertionFailedError.class, () -> SearchQualityTest.decideAvailability(false, "TRUE"));
    }

    @Test
    void unreachableLocallySkipsInsteadOfFailing() {
        assertThrows(TestAbortedException.class, () -> SearchQualityTest.decideAvailability(false, null));
        assertThrows(TestAbortedException.class, () -> SearchQualityTest.decideAvailability(false, "false"));
    }

    @Test
    void reachableRunsInBothEnvironments() {
        assertDoesNotThrow(() -> SearchQualityTest.decideAvailability(true, "true"));
        assertDoesNotThrow(() -> SearchQualityTest.decideAvailability(true, null));
    }
}
