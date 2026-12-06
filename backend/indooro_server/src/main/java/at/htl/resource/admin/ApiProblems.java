package at.htl.resource.admin;

import at.htl.admin.dto.ErrorLogDtos.ApiErrorResponse;
import at.htl.admin.dto.ErrorLogDtos.Violation;
import at.htl.admin.service.ErrorLogService;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;

import java.time.Instant;
import java.util.Comparator;
import java.util.List;

/**
 * The one place that builds API error bodies (RFC 9457 members on top of the existing envelope). Mappers, the
 * rate-limit filter and resources that answer an error themselves call {@link #build} and {@link #response}.
 */
public final class ApiProblems {

    public static final String TYPE_ABOUT_BLANK = "about:blank";
    public static final String PROBLEM_JSON = "application/problem+json";
    public static final int MAX_VIOLATIONS = 100;

    private static final Comparator<Violation> VIOLATION_ORDER = Comparator
            .comparing(Violation::field, Comparator.nullsFirst(Comparator.naturalOrder()))
            .thenComparing(Violation::message, Comparator.nullsFirst(Comparator.naturalOrder()));

    private ApiProblems() {
    }

    /** Fixed German title per status (class). */
    public static String titleFor(int status) {
        return switch (status) {
            case 400 -> "Ungültige Anfrage";
            case 401 -> "Nicht angemeldet";
            case 403 -> "Keine Berechtigung";
            case 404 -> "Nicht gefunden";
            case 409 -> "Konflikt";
            case 413, 415 -> "Anfrage nicht verarbeitbar";
            case 429 -> "Zu viele Anfragen";
            case 503 -> "Dienst nicht erreichbar";
            default -> status >= 500 ? "Interner Serverfehler" : "Anfrage fehlgeschlagen";
        };
    }

    /**
     * Builds the error body. {@code code} null means the status default. 5xx bodies always carry the generic text
     * (no internal detail); violations are kept only for {@code VALIDATION_FAILED}, sorted and cut at 100.
     */
    public static ApiErrorResponse build(int status, ApiErrorCode code, String detail, String method, String path,
                                         String correlationId, List<Violation> violations) {
        ApiErrorCode effective = code == null ? ApiErrorCode.forStatus(status) : code;
        String text = status >= 500 ? ErrorLogService.SERVER_ERROR_MESSAGE : detail;
        List<Violation> listed = null;
        if (effective == ApiErrorCode.VALIDATION_FAILED && violations != null) {
            List<Violation> sorted = violations.stream().sorted(VIOLATION_ORDER).toList();
            if (sorted.size() > MAX_VIOLATIONS) {
                text = text + " Es werden nur die ersten " + MAX_VIOLATIONS + " von " + sorted.size()
                        + " Verstößen angezeigt (Liste gekürzt).";
                sorted = sorted.subList(0, MAX_VIOLATIONS);
            }
            listed = sorted;
        }
        return new ApiErrorResponse(status, text, method, path, Instant.now(), correlationId, TYPE_ABOUT_BLANK,
                titleFor(status), text, path, effective.name(), listed);
    }

    /** {@code application/problem+json} when the request lists it in {@code Accept}, else {@code application/json}. */
    public static String mediaTypeFor(List<MediaType> acceptable) {
        if (acceptable != null) {
            for (MediaType type : acceptable) {
                if (type != null && "application".equalsIgnoreCase(type.getType())
                        && "problem+json".equalsIgnoreCase(type.getSubtype())) {
                    return PROBLEM_JSON;
                }
            }
        }
        return MediaType.APPLICATION_JSON;
    }

    /** Same as {@link #mediaTypeFor(List)}; a malformed header never breaks the error answer. */
    public static String mediaTypeFor(jakarta.ws.rs.core.HttpHeaders headers) {
        try {
            return headers == null ? MediaType.APPLICATION_JSON : mediaTypeFor(headers.getAcceptableMediaTypes());
        } catch (RuntimeException malformed) {
            return MediaType.APPLICATION_JSON;
        }
    }

    public static Response.ResponseBuilder response(ApiErrorResponse payload, String mediaType) {
        return Response.status(payload.status()).type(mediaType).entity(payload);
    }
}
