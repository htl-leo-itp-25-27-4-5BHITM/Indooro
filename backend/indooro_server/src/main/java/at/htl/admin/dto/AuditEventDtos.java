package at.htl.admin.dto;

import com.fasterxml.jackson.databind.JsonNode;
import org.eclipse.microprofile.openapi.annotations.media.Schema;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Read model of the scoped audit view ({@code /api/admin/audit-events}). */
public final class AuditEventDtos {

    private AuditEventDtos() {
    }

    public record AuditEvent(
            @Schema(required = true) UUID id,
            @Schema(required = true) Instant createdAt,
            @Schema(required = true) String entityType,
            @Schema(required = true) UUID entityId,
            @Schema(required = true) String action,
            String summary,
            String actorRole,
            String actorLabel,
            UUID storeId,
            UUID regionId
    ) {
    }

    public record AuditEventPage(@Schema(required = true) List<AuditEvent> entries, @Schema(required = true) String nextCursor) {
    }

    /** {@code before}/{@code after} are null when absent or when above the size cap (see the truncated flags). */
    public record AuditEventDetail(
            @Schema(required = true) UUID id,
            @Schema(required = true) Instant createdAt,
            @Schema(required = true) String entityType,
            @Schema(required = true) UUID entityId,
            @Schema(required = true) String action,
            String summary,
            String actorRole,
            String actorLabel,
            String actorSubject,
            UUID storeId,
            UUID regionId,
            JsonNode before,
            JsonNode after,
            @Schema(required = true) boolean beforeTruncated,
            @Schema(required = true) boolean afterTruncated
    ) {
    }
}
