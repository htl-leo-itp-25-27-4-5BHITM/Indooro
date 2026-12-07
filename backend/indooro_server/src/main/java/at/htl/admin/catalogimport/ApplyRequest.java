package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/** Body of {@code POST .../apply}. Null booleans mean false (or the session option when it was set at creation). */
@JsonIgnoreProperties(ignoreUnknown = true)
public record ApplyRequest(Boolean removeMissing, Boolean skipRejected, Integer confirmChanged, Integer confirmRemoved,
                           Boolean confirmMassRemoval) {
}
