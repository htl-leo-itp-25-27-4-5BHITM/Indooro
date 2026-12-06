package at.htl.resource.admin;

import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;

/** A {@link WebApplicationException} that carries a specific {@link ApiErrorCode} for the error body. */
public class ApiException extends WebApplicationException {

    private final ApiErrorCode code;

    public ApiException(ApiErrorCode code, String message, Response.Status status) {
        super(message, status);
        this.code = code;
    }

    public ApiException(ApiErrorCode code, String message, Throwable cause, Response.Status status) {
        super(message, cause, status);
        this.code = code;
    }

    public ApiErrorCode code() {
        return code;
    }
}
