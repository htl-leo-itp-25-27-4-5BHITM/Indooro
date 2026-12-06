package at.htl.config;

import io.quarkus.vertx.http.runtime.filters.Filters;
import io.vertx.ext.web.RoutingContext;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import org.jboss.logging.Logger;
import org.jboss.logging.MDC;
import org.jboss.resteasy.reactive.server.ServerRequestFilter;
import org.jboss.resteasy.reactive.server.ServerResponseFilter;

/**
 * Assigns a request id to every HTTP request (also 401, 404 and 429), returns it as {@code X-Request-Id}, puts it
 * into the logging context and writes one access line per request. The line holds no client address, query string,
 * header value, body or user name.
 */
@ApplicationScoped
public class RequestContextFilter {

    static final String ACCESS_LOGGER = "indooro.access";
    private static final Logger ACCESS = Logger.getLogger(ACCESS_LOGGER);

    void register(@Observes Filters filters) {
        // Above ApiResponseHeadersFilter (3000): runs before authentication and REST matching can end the request.
        filters.register(this::handle, 3100);
    }

    private void handle(RoutingContext context) {
        String requestId = RequestIds.resolve(context.request().getHeader(RequestIds.HEADER));
        context.put(RequestIds.MDC_KEY, requestId);
        context.response().putHeader(RequestIds.HEADER, requestId);
        MDC.put(RequestIds.MDC_KEY, requestId);
        long start = System.nanoTime();
        context.addBodyEndHandler(ignored -> {
            String rawPath = context.request().path();
            String path = PathTemplates.normalize(rawPath);
            Logger.Level level = isQuiet(rawPath) ? Logger.Level.DEBUG : Logger.Level.INFO;
            if (ACCESS.isEnabled(level)) {
                long durationMs = Math.max(0, (System.nanoTime() - start) / 1_000_000);
                MDC.put(RequestIds.MDC_KEY, requestId);
                ACCESS.logf(level, "method=%s path=%s status=%d durationMs=%d",
                        context.request().method().name(), path, context.response().getStatusCode(), durationMs);
            }
        });
        context.next();
    }

    /**
     * The logging context of the event loop is not visible on the worker thread of a blocking REST method
     * (verified by RequestContextFilterTest), so the id is set again where the resource method runs.
     */
    @ServerRequestFilter
    public void bindToWorker(RoutingContext context) {
        Object id = context.get(RequestIds.MDC_KEY);
        if (id != null) {
            MDC.put(RequestIds.MDC_KEY, id.toString());
        }
    }

    /** Clears the id from pooled worker threads once the response is built. */
    @ServerResponseFilter
    public void unbindFromWorker() {
        MDC.remove(RequestIds.MDC_KEY);
    }

    private static boolean isQuiet(String path) {
        return path != null && (path.startsWith("/q/health") || path.startsWith("/q/metrics"));
    }
}
