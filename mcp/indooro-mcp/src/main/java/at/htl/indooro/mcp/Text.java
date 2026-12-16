package at.htl.indooro.mcp;

/** Free text from the database is data: it is cut to a fixed length. */
final class Text {

    private Text() {
    }

    static String limit(String value, int max) {
        if (value == null || value.length() <= max) {
            return value;
        }
        return value.substring(0, max) + "…";
    }
}
