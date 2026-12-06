package at.htl.admin.dto;

import com.fasterxml.jackson.databind.JsonNode;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Read model of the scoped audit view ({@code /api/admin/audit-events}). */
public final class AuditEventDtos {

    private AuditEventDtos() {
    }

    public record AuditEvent(
            UUID id,
            Instant createdAt,
            String entityType,
            UUID entityId,
            String action,
            String summary,
            String actorRole,
            String actorLabel,
            UUID storeId,
            UUID regionId
    ) {
    }

    public record AuditEventPage(List<AuditEvent> entries, String nextCursor) {
    }

    /** {@code before}/{@code after} are null when absent or when above the size cap (see the truncated flags). */
    public record AuditEventDetail(
            UUID id,
            Instant createdAt,
            String entityType,
            UUID entityId,
            String action,
            String summary,
            String actorRole,
            String actorLabel,
            String actorSubject,
            UUID storeId,
            UUID regionId,
            JsonNode before,
            JsonNode after,
            boolean beforeTruncated,
            boolean afterTruncated
    ) {
    }
}
