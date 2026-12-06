package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Options given at creation; the apply request carries the authoritative values. */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ImportOptions(Boolean removeMissing, Boolean skipRejected) {

    public static final ImportOptions NONE = new ImportOptions(false, false);

    public boolean removeMissingOrDefault() {
        return Boolean.TRUE.equals(removeMissing);
    }

    public boolean skipRejectedOrDefault() {
        return Boolean.TRUE.equals(skipRejected);
    }
}
