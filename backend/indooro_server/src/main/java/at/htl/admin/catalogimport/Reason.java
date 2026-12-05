package at.htl.admin.catalogimport;

/** A reason code with its German text. {@link #asMessage()} is the "CODE: text" form of the API. */
public record Reason(ReasonCode code, String text) {

    public String asMessage() {
        return code.name() + ": " + text;
    }
}
