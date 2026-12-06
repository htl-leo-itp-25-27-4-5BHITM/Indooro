package at.htl.perf;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * Token scan of the "no wall-clock gate" rule. The tokens are assembled from parts so that this class and its
 * test do not contain them literally.
 */
final class WallClockScan {

    static final List<String> TOKENS = List.of(
            "nano" + "Time",
            "current" + "TimeMillis",
            "Instant" + ".now",
            "LocalDateTime" + ".now",
            "assert" + "Timeout",
            "@" + "Timeout",
            "." + "took()");

    /** The only class that may read a clock, and this scan with its test (tokens are built from parts there). */
    private static final Set<String> EXEMPT = Set.of("Informational.java");

    private WallClockScan() {
    }

    static boolean isExempt(String fileName) {
        return EXEMPT.contains(fileName);
    }

    /** One entry per token found: file name and token. */
    static List<String> violations(String file, String source) {
        List<String> found = new ArrayList<>();
        for (String token : TOKENS) {
            if (source.contains(token)) {
                found.add(file + " uses " + token);
            }
        }
        return found;
    }
}
