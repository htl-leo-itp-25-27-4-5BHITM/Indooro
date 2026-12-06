package at.htl.testsupport;

import org.junit.jupiter.api.extension.ConditionEvaluationResult;
import org.junit.jupiter.api.extension.ExecutionCondition;
import org.junit.jupiter.api.extension.ExtensionConfigurationException;
import org.junit.jupiter.api.extension.ExtensionContext;

import java.net.InetSocketAddress;
import java.net.Socket;
import java.util.function.BiPredicate;

/** Condition behind {@link RequiresPostgres}: run when reachable, skip locally, fail when {@code CI=true}. */
public class PostgresAvailabilityCondition implements ExecutionCondition {

    static final int TIMEOUT_MILLIS = 1000;

    @Override
    public ConditionEvaluationResult evaluateExecutionCondition(ExtensionContext context) {
        String name = context.getTestClass().map(Class::getSimpleName).orElse("Testklasse");
        return decide(System.getenv("DB_HOST"), System.getenv("DB_PORT"), System.getenv("CI"),
                PostgresAvailabilityCondition::reachable, name);
    }

    /** Pure decision; the probe is injectable so that no socket is needed in unit tests. */
    static ConditionEvaluationResult decide(String host, String port, String ci,
                                            BiPredicate<String, Integer> probe, String className) {
        String effectiveHost = host == null || host.isBlank() ? "localhost" : host;
        int effectivePort = port == null || port.isBlank() ? 5432 : Integer.parseInt(port.trim());
        if (probe.test(effectiveHost, effectivePort)) {
            return ConditionEvaluationResult.enabled("PostgreSQL erreichbar");
        }
        if ("true".equalsIgnoreCase(ci)) {
            throw new ExtensionConfigurationException(
                    "PostgreSQL nicht erreichbar - in der CI duerfen die Integrationstests nicht uebersprungen werden.");
        }
        return ConditionEvaluationResult.disabled("PostgreSQL nicht erreichbar - " + className + " uebersprungen");
    }

    private static boolean reachable(String host, int port) {
        try (Socket socket = new Socket()) {
            socket.connect(new InetSocketAddress(host, port), TIMEOUT_MILLIS);
            return true;
        } catch (Exception e) {
            return false;
        }
    }
}
