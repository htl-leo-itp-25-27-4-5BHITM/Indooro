package at.htl.admin.catalogimport;

import com.fasterxml.jackson.annotation.JsonProperty;

import java.util.Map;

/** Counts of a session. {@code fachReiheChecked} is "format": the layout holds no capacity for fach and reihe. */
public record ImportSummary(int rows,
                            @JsonProperty("new") int newCount,
                            int changed,
                            int unchanged,
                            int missing,
                            int rejected,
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
