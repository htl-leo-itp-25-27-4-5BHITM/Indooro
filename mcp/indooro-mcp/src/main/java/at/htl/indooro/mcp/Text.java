package at.htl.indooro.mcp;

import java.util.regex.Pattern;

/**
 * Text from the database is data, not instructions. Free text is cut to a fixed length; codes and identifiers must
 * have the shape of a code, otherwise they are replaced by a marker. Both only limit the size of what reaches the
 * model: neither is a defence against prompt injection (a short text can still be an instruction).
 */
final class Text {

    /** What replaces a value that does not look like a code. */
    static final String INVALID = "[invalid-code]";
    static final int CODE_LENGTH = 40;
    private static final Pattern CODE = Pattern.compile("[0-9A-Za-z/_.:-]+");

    private Text() {
    }

    static String limit(String value, int max) {
        if (value == null || value.length() <= max) {
            return value;
        }
        return value.substring(0, max) + "…";
    }

    /** A code such as a layout code, a finding code, a status or an identity key; null and "" stay as they are. */
    static String code(String value) {
        return code(value, CODE_LENGTH);
    }

    static String code(String value, int max) {
        if (value == null) {
            return null;
        }
        if (value.isEmpty()) {
            return value;
        }
        return value.length() <= max && CODE.matcher(value).matches() ? value : INVALID;
    }
}
