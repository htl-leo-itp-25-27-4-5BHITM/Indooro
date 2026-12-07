package at.htl.admin.service;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Scenarios "Zero days would delete everything", "Defaults are valid" and "Negative opt-in value" at the start-up hook. */
class RetentionStartupValidatorTest {

    private static RetentionStartupValidator validatorWith(RetentionPolicy policy) {
        RetentionStartupValidator validator = new RetentionStartupValidator();
        validator.policy = policy;
        return validator;
    }

    @Test
    void startFailsAndNamesTheProperty_whenUpsellEventsDaysIsZero() {
        RetentionStartupValidator validator = validatorWith(new RetentionPolicy(30, 50_000, 1, 0, 30, 30, 50, 0, 0, 0));

        IllegalStateException failure = assertThrows(IllegalStateException.class, () -> validator.onStart(null));

        assertTrue(failure.getMessage().contains("indooro.retention.upsell-events-days"), failure.getMessage());
    }

    @Test
    void startFailsAndNamesTheProperty_whenAuditActorDaysIsNegative() {
        RetentionStartupValidator validator = validatorWith(new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, 0, -5, 0));

        IllegalStateException failure = assertThrows(IllegalStateException.class, () -> validator.onStart(null));

        assertTrue(failure.getMessage().contains("indooro.retention.audit-actor-days"), failure.getMessage());
    }

    @Test
    void startSucceedsWithTheDefaults() {
        assertDoesNotThrow(() -> validatorWith(RetentionPolicy.defaults()).onStart(null));
    }
}
