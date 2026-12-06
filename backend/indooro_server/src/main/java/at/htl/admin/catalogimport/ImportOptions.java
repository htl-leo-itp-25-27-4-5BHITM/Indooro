package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

import java.util.List;

/**
 * Options given at creation; the apply request carries the authoritative values.
 * {@code missingScope} (entries {@code "category/meter"}) and {@code removeMissingBlockedReason} are set by the
 * Belegplan import only (add-belegplan-pdf-catalog-import); the public create endpoint drops them.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ImportOptions(Boolean removeMissing, Boolean skipRejected, List<String> missingScope,
                            String removeMissingBlockedReason) {

    public static final ImportOptions NONE = new ImportOptions(false, false);

    public ImportOptions(Boolean removeMissing, Boolean skipRejected) {
        this(removeMissing, skipRejected, null, null);
    }

    public boolean removeMissingOrDefault() {
        return Boolean.TRUE.equals(removeMissing);
    }

    public boolean skipRejectedOrDefault() {
        return Boolean.TRUE.equals(skipRejected);
    }

    /** The options a client may set: the Belegplan fields are dropped. */
    public ImportOptions publicPart() {
        return new ImportOptions(removeMissing, skipRejected);
    }
}
