package at.htl.admin.dto;

import java.time.Instant;
import java.util.List;

public final class RetentionDtos {

    private RetentionDtos() {
    }

    public record RetentionResponse(List<RetentionStepDto> steps) {
    }

    /** {@code lastRun} ist {@code null}, solange der Schritt seit dem Start nicht lief. */
    public record RetentionStepDto(String id, String label, String target, String kind, int value, String property,
                                   boolean enabled, LastRunDto lastRun) {
    }

    /** {@code result} ist {@code OK} oder {@code FAILED}. */
    public record LastRunDto(Instant at, long changed, String result) {
    }
}
