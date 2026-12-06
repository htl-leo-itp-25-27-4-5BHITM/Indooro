package at.htl.resource.admin;

/**
 * Stable machine codes of API error bodies. The enum name is the wire value. Codes are append-only: renaming
 * or reusing one is a breaking change of the contract ({@code ApiErrorResponse.code}).
 */
public enum ApiErrorCode {
    BAD_REQUEST,
    UNAUTHORIZED,
    FORBIDDEN,
    NOT_FOUND,
    METHOD_NOT_ALLOWED,
    CONFLICT,
    PAYLOAD_TOO_LARGE,
    UNSUPPORTED_MEDIA_TYPE,
    RATE_LIMITED,
    SERVICE_UNAVAILABLE,
    CLIENT_ERROR,
    INTERNAL_ERROR,
    VALIDATION_FAILED,
    DUPLICATE,
    CATALOG_UNAVAILABLE,
    STORE_REQUIRED,
    OFFER_PRODUCT_UNKNOWN,
    OFFER_PERIOD_INVALID,
    OFFER_PRICE_INVALID,
    OFFER_LABEL_INVALID,
    OFFER_OVERLAP,
    PLACEMENT_NO_SHELF,
    NO_ACTIVE_LAYOUT;

    /** Default code derived from the HTTP status. */
    public static ApiErrorCode forStatus(int status) {
        return switch (status) {
            case 400 -> BAD_REQUEST;
            case 401 -> UNAUTHORIZED;
            case 403 -> FORBIDDEN;
            case 404 -> NOT_FOUND;
            case 405 -> METHOD_NOT_ALLOWED;
            case 409 -> CONFLICT;
            case 413 -> PAYLOAD_TOO_LARGE;
            case 415 -> UNSUPPORTED_MEDIA_TYPE;
            case 429 -> RATE_LIMITED;
            case 503 -> SERVICE_UNAVAILABLE;
            default -> status >= 500 ? INTERNAL_ERROR : CLIENT_ERROR;
        };
    }
}
