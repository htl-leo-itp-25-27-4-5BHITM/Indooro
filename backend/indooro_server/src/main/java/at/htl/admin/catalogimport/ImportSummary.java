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
                            String fachReiheChecked,
                            int adopted,
                            int moved) {

    /** Summary without the key counters (sessions created before the product key existed). */
    public ImportSummary(int rows, int newCount, int changed, int unchanged, int missing, int rejected,
                         Map<String, Integer> reasons, String fachReiheChecked) {
        this(rows, newCount, changed, unchanged, missing, rejected, reasons, fachReiheChecked, 0, 0);
    }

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
