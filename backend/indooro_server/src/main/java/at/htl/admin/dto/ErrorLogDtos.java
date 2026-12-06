package at.htl.admin.dto;

import com.fasterxml.jackson.annotation.JsonInclude;

import at.htl.resource.admin.ApiErrorCode;
import at.htl.resource.admin.ApiProblems;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class ErrorLogDtos {

    private ErrorLogDtos() {
    }

    public record ErrorLogEntry(
            UUID id,
            int statusCode,
            String method,
            String path,
            String message,
            String errorType,
            String stackTrace,
            Instant createdAt
    ) {
    }

    public record ErrorLogResponse(
            int limit,
            List<ErrorLogEntry> entries
    ) {
    }

    /**
     * Fehlerantwort der API: die bisherigen Mitglieder ({@code status}, {@code error}, {@code method}, {@code path},
     * {@code timestamp}, {@code correlationId} nur bei 5xx) plus die RFC-9457-Mitglieder {@code type}, {@code title},
     * {@code detail} (gleich {@code error}) und {@code instance} (gleich {@code path}) sowie {@code code}
     * (stabiler Maschinencode) und {@code violations} (nur bei {@code VALIDATION_FAILED}).
     * Erzeugt wird sie ueber {@link at.htl.resource.admin.ApiProblems}.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record ApiErrorResponse(
            int status,
            String error,
            String method,
            String path,
            Instant timestamp,
            String correlationId,
            String type,
            String title,
            String detail,
            String instance,
            String code,
            List<Violation> violations
    ) {

        public ApiErrorResponse(int status, String error, String method, String path, Instant timestamp,
                                String correlationId) {
            this(status, error, method, path, timestamp, correlationId, ApiProblems.TYPE_ABOUT_BLANK,
                    ApiProblems.titleFor(status), error, path, ApiErrorCode.forStatus(status).name(), null);
        }

        public ApiErrorResponse(int status, String error, String method, String path, Instant timestamp) {
            this(status, error, method, path, timestamp, null);
        }
    }

    /** Einzelne Bean-Validation-Verletzung; {@code field} fehlt, wenn der Pfad keinen Property-Knoten hat. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Violation(String field, String message) {
    }
}
