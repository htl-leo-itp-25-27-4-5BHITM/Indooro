package at.htl.config;

import java.util.Set;

/** Names and the fixed tag value sets of the custom meters. Tag values never come from request data. */
public final class MetricsConfig {

    public static final String RATELIMIT_REJECTED = "indooro.ratelimit.rejected";
    public static final String OPENAI_RANKING = "indooro.openai.ranking";
    public static final String DEPENDENCY_UP = "indooro.dependency.up";

    public static final String PDF_PARSE_ABANDONED = "indooro.pdf.parse.abandoned";
    public static final String PDF_PARSE_REJECTED = "indooro.pdf.parse.rejected";
    public static final String PDF_PARSE_ABANDONED_RUNNING = "indooro.pdf.parse.abandoned.running";

    public static final String TAG_GROUP = "group";
    public static final String TAG_OUTCOME = "outcome";
    public static final String TAG_DEPENDENCY = "dependency";

    /** Rate-limit groups of MobileRateLimitFilter (route-order was added to the filter after the spec was written). */
    public static final Set<String> RATELIMIT_GROUPS = Set.of("upsell", "upsell-event", "heavy", "route-order");
    public static final String OUTCOME_OK = "ok";
    public static final String OUTCOME_HTTP_ERROR = "http_error";
    public static final String OUTCOME_IO_ERROR = "io_error";
    public static final String OUTCOME_FALLBACK = "fallback";
    public static final Set<String> OPENAI_OUTCOMES =
            Set.of(OUTCOME_OK, OUTCOME_HTTP_ERROR, OUTCOME_IO_ERROR, OUTCOME_FALLBACK);
    public static final Set<String> DEPENDENCIES = Set.of("postgres", "opensearch", "keycloak");

    private MetricsConfig() {
    }
}
