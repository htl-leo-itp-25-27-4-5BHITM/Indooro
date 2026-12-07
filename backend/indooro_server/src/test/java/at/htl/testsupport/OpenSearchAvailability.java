package at.htl.testsupport;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.Assumptions;

/**
 * One rule for every test class that needs a real OpenSearch: run when it is reachable, skip locally
 * when it is not, fail when it is not and {@code CI=true} (no silent skipping in CI).
 * {@link #decide} is pure (no environment, no socket); {@link #require} applies the decision.
 */
public final class OpenSearchAvailability {

    public enum Outcome { RUN, SKIP, FAIL }

    public record Decision(Outcome outcome, String message) {}

    private OpenSearchAvailability() {}

    /** Socket probe of {@code localhost:port} (500 ms); the only probe OpenSearch test classes call. */
    public static boolean probe(int port) {
        return ServiceProbe.isLocalReachable(port);
    }

    static Decision decide(boolean reachable, String ci, int port, String className) {
        if (reachable) {
            return new Decision(Outcome.RUN, "OpenSearch erreichbar");
        }
        if ("true".equalsIgnoreCase(ci)) {
            return new Decision(Outcome.FAIL, "OpenSearch nicht erreichbar auf localhost:" + port + " - " + className
                    + " darf in der CI nicht uebersprungen werden. Dienst opensearch von Job backend-test pruefen.");
        }
        return new Decision(Outcome.SKIP,
                "OpenSearch nicht erreichbar - " + className + " uebersprungen (localhost:" + port + ")");
    }

    static void require(Decision decision) {
        switch (decision.outcome()) {
            case FAIL -> Assertions.fail(decision.message());
            case SKIP -> Assumptions.assumeTrue(false, decision.message());
            case RUN -> { }
        }
    }

    public static void require(boolean reachable, int port, String className) {
        require(decide(reachable, System.getenv("CI"), port, className));
    }
}
