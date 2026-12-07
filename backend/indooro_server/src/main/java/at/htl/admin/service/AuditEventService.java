package at.htl.admin.service;

import at.htl.admin.dto.AuditEventDtos;
import at.htl.admin.entity.AuditLogEntity;
import at.htl.admin.repository.AuditLogRepository;
import com.fasterxml.jackson.databind.JsonNode;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.BadRequestException;
import jakarta.ws.rs.NotFoundException;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.time.format.DateTimeParseException;
import java.util.Base64;
import java.util.List;
import java.util.UUID;

/** Scoped, filtered, keyset-paged read access to {@code audit_logs}. */
@ApplicationScoped
public class AuditEventService {

    public static final int DEFAULT_LIMIT = 25;
    public static final int MAX_LIMIT = 100;
    public static final int MAX_SNAPSHOT_BYTES = 64 * 1024;
    static final int MAX_TYPE_LENGTH = 40;
    static final int MAX_ACTOR_LENGTH = 120;
    static final String ADMIN_ONLY_TYPE = "USER_ACCESS";

    @Inject
    AuditLogRepository auditLogRepository;

    @Inject
    AdminAccessService adminAccessService;

    public AuditEventDtos.AuditEventPage list(UUID storeId, UUID regionId, String entityType, String action,
                                              String actor, String from, String to, Integer limit, String cursor) {
        int pageSize = limit == null ? DEFAULT_LIMIT : limit;
        if (pageSize < 1 || pageSize > MAX_LIMIT) {
            throw new BadRequestException("limit muss zwischen 1 und " + MAX_LIMIT + " liegen.");
        }
        String type = trimToNull(entityType);
        String act = trimToNull(action);
        String actorPrefix = trimToNull(actor);
        requireLength(type, MAX_TYPE_LENGTH, "entityType");
        requireLength(act, MAX_TYPE_LENGTH, "action");
        requireLength(actorPrefix, MAX_ACTOR_LENGTH, "actor");
        Instant fromInstant = parseInstant(from, "from");
        Instant toInstant = parseInstant(to, "to");
        if (fromInstant != null && toInstant != null && !fromInstant.isBefore(toInstant)) {
            throw new BadRequestException("from muss vor to liegen.");
        }
        AuditLogRepository.Cursor position = decodeCursor(cursor);

        CurrentAdminUser user = adminAccessService.currentUser();
        UUID effectiveStore = storeId;
        UUID effectiveRegion = regionId;
        if (storeId != null) {
            adminAccessService.requireStoreAccess(storeId);
        }
        if (regionId != null) {
            adminAccessService.requireRegionAccess(regionId);
        }
        boolean admin = user.role() == AdminRole.ADMIN;
        if (user.role() == AdminRole.REGION_MANAGER) {
            effectiveRegion = user.assignment().region.id;
        } else if (user.role() == AdminRole.STORE_MANAGER) {
            effectiveStore = user.assignment().store.id;
            effectiveRegion = null;
        }

        AuditLogRepository.Filter filter = new AuditLogRepository.Filter(effectiveStore, effectiveRegion, type, act,
                actorPrefix, fromInstant, toInstant, !admin);
        List<AuditLogEntity> rows = auditLogRepository.listPage(filter, position, pageSize + 1);
        boolean more = rows.size() > pageSize;
        List<AuditLogEntity> page = more ? rows.subList(0, pageSize) : rows;
        String next = more ? encodeCursor(page.get(page.size() - 1)) : null;
        return new AuditEventDtos.AuditEventPage(page.stream().map(AuditEventService::toEvent).toList(), next);
    }

    public AuditEventDtos.AuditEventDetail get(UUID id) {
        CurrentAdminUser user = adminAccessService.currentUser();
        AuditLogEntity entry = auditLogRepository.findScoped(id)
                .filter(row -> visibleTo(user, row))
                .orElseThrow(() -> new NotFoundException("Eintrag nicht gefunden."));
        boolean beforeTooLarge = tooLarge(entry.beforeJson);
        boolean afterTooLarge = tooLarge(entry.afterJson);
        return new AuditEventDtos.AuditEventDetail(entry.id, entry.createdAt, entry.entityType, entry.entityId,
                entry.action, entry.summary, entry.actorRole, entry.actorLabel,
                user.role() == AdminRole.ADMIN ? entry.actorSubject : null, entry.storeId, entry.regionId,
                beforeTooLarge ? null : entry.beforeJson, afterTooLarge ? null : entry.afterJson,
                beforeTooLarge, afterTooLarge);
    }

    static boolean visibleTo(CurrentAdminUser user, AuditLogEntity row) {
        return switch (user.role()) {
            case ADMIN -> true;
            case REGION_MANAGER -> !ADMIN_ONLY_TYPE.equals(row.entityType)
                    && row.regionId != null && row.regionId.equals(user.assignment().region.id);
            case STORE_MANAGER -> !ADMIN_ONLY_TYPE.equals(row.entityType)
                    && row.storeId != null && row.storeId.equals(user.assignment().store.id);
            case STORE_EDITOR, STORE_VIEWER -> false;
        };
    }

    static boolean tooLarge(JsonNode node) {
        return node != null && node.toString().getBytes(StandardCharsets.UTF_8).length > MAX_SNAPSHOT_BYTES;
    }

    /** Opaque cursor: base64url of {@code <createdAt in epoch micros>:<id>}. */
    static String encodeCursor(AuditLogEntity row) {
        Instant t = row.createdAt;
        long micros = Math.addExact(Math.multiplyExact(t.getEpochSecond(), 1_000_000L), t.getNano() / 1_000);
        String raw = micros + ":" + row.id;
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
    }

    static AuditLogRepository.Cursor decodeCursor(String cursor) {
        if (cursor == null || cursor.isBlank()) {
            return null;
        }
        try {
            String raw = new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8);
            int colon = raw.indexOf(':');
            long micros = Long.parseLong(raw.substring(0, colon));
            UUID id = UUID.fromString(raw.substring(colon + 1));
            return new AuditLogRepository.Cursor(Instant.EPOCH.plus(micros, ChronoUnit.MICROS), id);
        } catch (RuntimeException exception) {
            throw new BadRequestException("cursor ist ungültig.");
        }
    }

    private static AuditEventDtos.AuditEvent toEvent(AuditLogEntity row) {
        return new AuditEventDtos.AuditEvent(row.id, row.createdAt, row.entityType, row.entityId, row.action,
                row.summary, row.actorRole, row.actorLabel, row.storeId, row.regionId);
    }

    private static Instant parseInstant(String value, String name) {
        String trimmed = trimToNull(value);
        if (trimmed == null) {
            return null;
        }
        try {
            return Instant.parse(trimmed);
        } catch (DateTimeParseException exception) {
            throw new BadRequestException(name + " muss ein ISO-8601-Zeitpunkt sein.");
        }
    }

    private static void requireLength(String value, int max, String name) {
        if (value != null && value.length() > max) {
            throw new BadRequestException(name + " darf höchstens " + max + " Zeichen haben.");
        }
    }

    private static String trimToNull(String value) {
        if (value == null) {
            return null;
        }
        String trimmed = value.trim();
        return trimmed.isEmpty() ? null : trimmed;
    }
}
