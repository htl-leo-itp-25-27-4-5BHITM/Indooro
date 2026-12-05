package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonProperty;
import org.eclipse.microprofile.openapi.annotations.media.Schema;

import java.util.Map;

/** Counts of a session. {@code fachReiheChecked} is "format": the layout holds no capacity for fach and reihe. */
public record ImportSummary(@Schema(required = true) int rows,
                            @Schema(required = true) @JsonProperty("new") int newCount,
                            @Schema(required = true) int changed,
                            @Schema(required = true) int unchanged,
                            @Schema(required = true) int missing,
                            @Schema(required = true) int rejected,
                            Map<String, Integer> reasons,
                            String fachReiheChecked) {

    public static final String FACH_REIHE_FORMAT_ONLY = "format";

    public int count(ImportAction action) {
        return switch (action) {
            case NEW -> newCount;
            case CHANGED -> changed;
            case UNCHANGED -> unchanged;
            case MISSING -> missing;
            case REJECTED -> rejected;
        };
    }
}
