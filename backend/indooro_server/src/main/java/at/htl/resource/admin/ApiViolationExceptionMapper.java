package at.htl.resource.admin;

import at.htl.admin.dto.ErrorLogDtos;
import at.htl.admin.dto.ErrorLogDtos.Violation;
import at.htl.admin.service.ErrorLogService;
import io.quarkus.security.identity.SecurityIdentity;
import jakarta.annotation.Priority;
import jakarta.inject.Inject;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.ConstraintViolationException;
import jakarta.validation.ElementKind;
import jakarta.validation.Path;
import jakarta.validation.ValidationException;
import jakarta.ws.rs.Priorities;
import jakarta.ws.rs.core.Context;
import jakarta.ws.rs.core.HttpHeaders;
import jakarta.ws.rs.core.Request;
import jakarta.ws.rs.core.Response;
import jakarta.ws.rs.core.UriInfo;
import jakarta.ws.rs.ext.ExceptionMapper;
import jakarta.ws.rs.ext.Provider;
import org.jboss.logging.Logger;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

/**
 * Answers Bean Validation failures with the shared error envelope: 400, {@code code=VALIDATION_FAILED} and
 * {@code violations}. A violation of a return value is a server bug and is answered as 500 like any unexpected error.
 */
@Provider
@Priority(Priorities.USER)
public class ApiViolationExceptionMapper implements ExceptionMapper<ValidationException> {

    private static final Logger LOG = Logger.getLogger(ApiViolationExceptionMapper.class);
    static final String VALIDATION_MESSAGE = "Eingaben ungültig.";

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
    public Response toResponse(ValidationException exception) {
        String method = request == null ? "UNKNOWN" : request.getMethod();
        String path = uriInfo == null ? "unknown" : uriInfo.getPath();
        boolean clientError = exception instanceof ConstraintViolationException cve
                && !hasReturnValueViolation(cve.getConstraintViolations());
        int status = clientError ? 400 : 500;
        String correlationId = clientError ? null : UUID.randomUUID().toString();

        if (!clientError) {
            LOG.errorf(exception, "Unhandled validation error correlationId=%s method=%s path=%s",
                    correlationId, method, path);
        }
        try {
            errorLogService.record(status, method, path,
                    clientError ? VALIDATION_MESSAGE : ErrorLogService.SERVER_ERROR_MESSAGE, exception,
                    correlationId, identity != null && !identity.isAnonymous());
        } catch (RuntimeException logFailure) {
            // Error logging must never change the answer.
        }

        List<Violation> violations = clientError
                ? violationsOf(((ConstraintViolationException) exception).getConstraintViolations())
                : null;
        ErrorLogDtos.ApiErrorResponse payload = ApiProblems.build(status,
                clientError ? ApiErrorCode.VALIDATION_FAILED : null, VALIDATION_MESSAGE, method, path,
                correlationId, violations);
        return ApiProblems.response(payload, ApiProblems.mediaTypeFor(headers)).build();
    }

    static List<Violation> violationsOf(java.util.Set<ConstraintViolation<?>> violations) {
        List<Violation> result = new ArrayList<>();
        for (ConstraintViolation<?> violation : violations) {
            result.add(new Violation(fieldOf(violation.getPropertyPath()), violation.getMessage()));
        }
        return result;
    }

    /** Name of the last property node; method and parameter nodes are skipped. Null when there is none. */
    static String fieldOf(Path path) {
        String field = null;
        if (path != null) {
            for (Path.Node node : path) {
                if (node.getKind() == ElementKind.PROPERTY && node.getName() != null) {
                    field = node.getName();
                }
            }
        }
        return field;
    }

    private static boolean hasReturnValueViolation(java.util.Set<ConstraintViolation<?>> violations) {
        for (ConstraintViolation<?> violation : violations) {
            for (Path.Node node : violation.getPropertyPath()) {
                if (node.getKind() == ElementKind.RETURN_VALUE) {
                    return true;
                }
            }
        }
        return false;
    }
}
