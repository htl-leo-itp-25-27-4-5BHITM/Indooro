package at.htl.resource.admin;

import at.htl.admin.dto.ErrorLogDtos;
import at.htl.admin.catalogimport.belegplan.BelegplanRejectedException;
import at.htl.admin.service.ErrorLogService;
import at.htl.service.PdfImportService;
import at.htl.resource.CatalogBulkWriteException;
import at.htl.service.CatalogBulkResult;
import com.fasterxml.jackson.annotation.JsonUnwrapped;
import io.quarkus.security.identity.SecurityIdentity;
import jakarta.annotation.Priority;
import jakarta.inject.Inject;
import jakarta.ws.rs.Priorities;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Context;
import jakarta.ws.rs.core.HttpHeaders;
import jakarta.ws.rs.core.Request;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import jakarta.ws.rs.ext.ExceptionMapper;
import jakarta.ws.rs.ext.Provider;

import java.util.UUID;

@Provider
@Priority(Priorities.USER)
public class ApiWebApplicationExceptionMapper implements ExceptionMapper<WebApplicationException> {

    @Inject
    ErrorLogService errorLogService;

    @Inject
    SecurityIdentity identity;

    @Context
    UriInfo uriInfo;

    @Context
    Request request;

    @Context
    HttpHeaders headers;

    @Override
    public Response toResponse(WebApplicationException exception) {
        int status = exception.getResponse() == null
                ? Response.Status.BAD_REQUEST.getStatusCode()
                : exception.getResponse().getStatus();
        String method = request == null ? "UNKNOWN" : request.getMethod();
        String path = uriInfo == null ? "unknown" : uriInfo.getPath();
        String message = normalizeMessage(exception, status);
        boolean serverError = status >= 500;
        String correlationId = serverError
                ? at.htl.config.RequestIds.current().orElseGet(() -> UUID.randomUUID().toString())
                : null;

        try {
            errorLogService.record(status, method, path, message, exception, correlationId, isAuthenticated());
        } catch (RuntimeException logFailure) {
            // Error logging must never hide the API status that triggered the mapper.
        }

        ApiErrorCode code = exception instanceof ApiException apiException ? apiException.code() : null;
        ErrorLogDtos.ApiErrorResponse payload = ApiProblems.build(status, code, message, method, path,
                correlationId, null);

        return ApiProblems.response(payload, ApiProblems.mediaTypeFor(headers))
                .entity(exception instanceof CatalogBulkWriteException bulk
                        ? new CatalogBulkError(payload, bulk.result())
                        : exception instanceof BelegplanRejectedException rejected && rejected.report() != null
                        ? new BelegplanRejectedError(payload, rejected.report())
                        : payload)
                .build();
    }

    /** 422 of the Belegplan import: the error body plus the parse report. */
    public record BelegplanRejectedError(@JsonUnwrapped ErrorLogDtos.ApiErrorResponse error, PdfImportService.ParseReport report) {
    }

    public record CatalogBulkError(@JsonUnwrapped ErrorLogDtos.ApiErrorResponse error,
                                   @JsonUnwrapped CatalogBulkResult result) {
    }

    private String normalizeMessage(WebApplicationException exception, int status) {
        String raw = exception.getMessage();
        if (raw == null || raw.isBlank()) {
            return "Request failed with status " + status;
        }
        return raw;
    }

    private boolean isAuthenticated() {
        return identity != null && !identity.isAnonymous();
    }
}
