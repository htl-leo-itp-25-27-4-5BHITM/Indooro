package at.htl.config;

import java.util.regex.Pattern;

/** Turns a request path into a low-detail form for the access log: no ids, no trailing slash, bounded length. */
public final class PathTemplates {

    static final int MAX_LENGTH = 120;
    private static final Pattern ID_SEGMENT = Pattern.compile(
            "[0-9]+|[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    private PathTemplates() {
    }

    public static String normalize(String path) {
        if (path == null || path.isEmpty()) {
            return "/";
        }
        int query = path.indexOf('?');
        String clean = query >= 0 ? path.substring(0, query) : path;
        if (clean.isEmpty()) {
            return "/";
        }
        if (clean.length() > 1 && clean.endsWith("/")) {
            clean = clean.substring(0, clean.length() - 1);
        }
        StringBuilder out = new StringBuilder(clean.length());
        String[] segments = clean.split("/", -1);
        for (int i = 0; i < segments.length; i++) {
            if (i > 0) {
                out.append('/');
            }
            String segment = segments[i];
            out.append(ID_SEGMENT.matcher(segment).matches() ? "{id}" : segment);
        }
        String result = out.toString();
        if (result.isEmpty()) {
            return "/";
        }
        return result.length() <= MAX_LENGTH ? result : result.substring(0, MAX_LENGTH);
    }
}
