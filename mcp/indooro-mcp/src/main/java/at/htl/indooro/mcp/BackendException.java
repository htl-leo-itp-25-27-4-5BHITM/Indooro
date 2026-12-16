package at.htl.indooro.mcp;

/** A failed backend or login call, with a message that is safe to show to the MCP client. */
public class BackendException extends RuntimeException {

    private final int status;

    public BackendException(int status, String message) {
        super(message);
        this.status = status;
    }

    public int status() {
        return status;
    }
}
