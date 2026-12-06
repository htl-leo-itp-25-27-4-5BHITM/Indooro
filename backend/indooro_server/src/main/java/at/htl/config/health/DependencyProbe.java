package at.htl.config.health;

/** A live check of one external dependency. Implementations must not leak hosts, URLs or exception messages. */
public interface DependencyProbe {

    String DETAIL_OK = "ok";
    String DETAIL_TIMEOUT = "timeout";
    String DETAIL_UNREACHABLE = "unreachable";
    String DETAIL_HTTP_STATUS = "http_status";
    String DETAIL_STALE = "stale";
    String DETAIL_DISABLED = "disabled";

    /** Fixed dependency name: one of postgres, opensearch, keycloak. */
    String name();

    Result check();

    /** @param detail one of the DETAIL_ codes */
    record Result(boolean up, long latencyMs, String detail) {
        public static Result up(long latencyMs) {
            return new Result(true, latencyMs, DETAIL_OK);
        }

        public static Result down(long latencyMs, String detail) {
            return new Result(false, latencyMs, detail);
        }

        public static Result disabled() {
            return new Result(true, 0, DETAIL_DISABLED);
        }

        public Result withDetail(String newDetail) {
            return new Result(up, latencyMs, newDetail);
        }
    }
}
