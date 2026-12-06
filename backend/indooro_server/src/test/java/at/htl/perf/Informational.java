package at.htl.perf;

import java.util.function.Supplier;

/**
 * The only class of the benchmark code that reads a clock. It stores the elapsed time of a scenario in the report
 * under {@code informational} and offers no way to assert on it.
 */
public final class Informational {

    private Informational() {
    }

    public static <T> T timed(String scenario, Supplier<T> body) {
        long start = System.nanoTime();
        T result = body.get();
        long millis = (System.nanoTime() - start) / 1_000_000L;
        PerfReport.shared().informational(scenario, millis);
        return result;
    }
}
