package at.htl.testsupport;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ConditionEvaluationResult;
import org.junit.jupiter.api.extension.ExtensionConfigurationException;

import java.util.ArrayList;
import java.util.List;
import java.util.function.BiPredicate;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Pure decision logic of {@link PostgresAvailabilityCondition}; no socket, no Quarkus. */
class PostgresAvailabilityConditionTest {

    private static final BiPredicate<String, Integer> REACHABLE = (h, p) -> true;
    private static final BiPredicate<String, Integer> UNREACHABLE = (h, p) -> false;

    @Test
    void reachableEnablesWithAnyCiValue() {
        for (String ci : new String[] {null, "", "true", "false"}) {
            ConditionEvaluationResult r = PostgresAvailabilityCondition.decide("h", "5432", ci, REACHABLE, "X");
            assertFalse(r.isDisabled(), "ci=" + ci);
        }
    }

    @Test
    void unreachableWithoutCiIsSkippedWithGermanReason() {
        ConditionEvaluationResult r = PostgresAvailabilityCondition.decide("h", "5432", null, UNREACHABLE, "FooIT");
        assertTrue(r.isDisabled());
        assertTrue(r.getReason().orElseThrow().startsWith("PostgreSQL nicht erreichbar"));
    }

    @Test
    void unreachableWithCiFalseIsStillSkipped() {
        assertTrue(PostgresAvailabilityCondition.decide("h", "5432", "false", UNREACHABLE, "FooIT").isDisabled());
    }

    @Test
    void unreachableInCiFails() {
        for (String ci : new String[] {"true", "TRUE"}) {
            ExtensionConfigurationException e = assertThrows(ExtensionConfigurationException.class,
                    () -> PostgresAvailabilityCondition.decide("h", "5432", ci, UNREACHABLE, "FooIT"));
            assertTrue(e.getMessage().contains("in der CI"), e.getMessage());
        }
    }

    @Test
    void defaultsAreLocalhostAndPort5432() {
        List<String> seen = new ArrayList<>();
        PostgresAvailabilityCondition.decide(null, null, null, (h, p) -> {
            seen.add(h + ":" + p);
            return true;
        }, "FooIT");
        assertEquals(List.of("localhost:5432"), seen);
    }

    @Test
    void explicitHostAndPortAreProbed() {
        List<String> seen = new ArrayList<>();
        PostgresAvailabilityCondition.decide("db", "55432", null, (h, p) -> {
            seen.add(h + ":" + p);
            return true;
        }, "FooIT");
        assertEquals(List.of("db:55432"), seen);
    }
}
