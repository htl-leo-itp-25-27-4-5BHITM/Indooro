package at.htl.admin.service;

import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RetentionPolicyTest {

    @Test
    void defaultsRegisterEightStepsInOrderWithEffectiveValues() {
        RetentionPolicy policy = RetentionPolicy.defaults();

        List<RetentionStep> steps = policy.steps();

        assertEquals(List.of("error-logs", "upsell-cache", "upsell-events", "upsell-dismissals",
                "catalog-import-sessions", "legacy-layout-versions", "audit-actors", "disabled-access"),
                steps.stream().map(RetentionStep::id).toList());
        assertEquals(List.of(30, 1, 180, 30, 30, 50, 0, 0), steps.stream().map(RetentionStep::value).toList());
        assertEquals(List.of(true, true, true, true, true, true, false, false), steps.stream().map(RetentionStep::enabled).toList());
        assertTrue(steps.get(0).label().contains("50000"));
        assertEquals(RetentionKind.COUNT, steps.get(5).kind());
        assertDoesNotThrow(policy::validate);
    }

    @Test
    void defaultsMatchTheConfiguredPropertyNames() {
        assertEquals(List.of("indooro.error-logs.retention-days", "indooro.retention.upsell-cache-days",
                "indooro.retention.upsell-events-days", "indooro.retention.upsell-dismissals-days",
                "indooro.retention.catalog-import-days", "indooro.retention.legacy-layout-versions", "indooro.retention.audit-actor-days",
                "indooro.retention.disabled-access-days", "indooro.error-logs.max-rows"),
                RetentionPolicy.defaults().properties());
    }

    @Test
    void zeroDaysOfUpsellEventsIsRejectedWithThePropertyName() {
        RetentionPolicy policy = new RetentionPolicy(30, 50_000, 1, 0, 30, 30, 50, 0, 0);

        IllegalStateException failure = assertThrows(IllegalStateException.class, policy::validate);

        assertTrue(failure.getMessage().contains("indooro.retention.upsell-events-days"), failure.getMessage());
    }

    @Test
    void everyMandatoryValueBelowOneIsRejectedWithItsPropertyName() {
        assertRejects(new RetentionPolicy(-1, 50_000, 1, 180, 30, 30, 50, 0, 0), "indooro.error-logs.retention-days");
        assertRejects(new RetentionPolicy(30, 0, 1, 180, 30, 30, 50, 0, 0), "indooro.error-logs.max-rows");
        assertRejects(new RetentionPolicy(30, 50_000, 0, 180, 30, 30, 50, 0, 0), "indooro.retention.upsell-cache-days");
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 0, 30, 50, 0, 0), "indooro.retention.upsell-dismissals-days");
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 0, 0, 0), "indooro.retention.legacy-layout-versions");
    }

    @Test
    void zeroOrNegativeCatalogImportDaysIsRejectedWithThePropertyName() {
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 30, 0, 50, 0, 0), "indooro.retention.catalog-import-days");
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 30, -7, 50, 0, 0), "indooro.retention.catalog-import-days");
    }

    @Test
    void negativeOptInValuesAreRejectedZeroIsAllowed() {
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, -5, 0), "indooro.retention.audit-actor-days");
        assertRejects(new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, 0, -1), "indooro.retention.disabled-access-days");
        RetentionPolicy off = new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, 0, 0);
        assertDoesNotThrow(off::validate);
        assertFalse(off.steps().get(6).enabled());
        RetentionPolicy on = new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, 365, 90);
        assertDoesNotThrow(on::validate);
        assertTrue(on.steps().get(6).enabled());
        assertTrue(on.steps().get(7).enabled());
    }

    private static void assertRejects(RetentionPolicy policy, String property) {
        IllegalStateException failure = assertThrows(IllegalStateException.class, policy::validate);
        assertTrue(failure.getMessage().contains(property), failure.getMessage());
    }
}
