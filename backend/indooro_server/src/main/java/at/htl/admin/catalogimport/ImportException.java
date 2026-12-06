package at.htl.admin.catalogimport;

import jakarta.ws.rs.WebApplicationException;

/** An import-session error with a machine code; the API message is "CODE: text" (the error mapper has no code field). */
public class ImportException extends WebApplicationException {

    private final String code;

    public ImportException(int status, String code, String text) {
        super(code + ": " + text, status);
        this.code = code;
    }

    public String code() {
        return code;
    }

    public static ImportException conflict(String code, String text) {
        return new ImportException(409, code, text);
    }

    public static ImportException unprocessable(String code, String text) {
        return new ImportException(422, code, text);
    }

    public static ImportException badRequest(String code, String text) {
        return new ImportException(400, code, text);
    }

    public static ImportException unavailable(String code, String text) {
        return new ImportException(503, code, text);
    }
}
