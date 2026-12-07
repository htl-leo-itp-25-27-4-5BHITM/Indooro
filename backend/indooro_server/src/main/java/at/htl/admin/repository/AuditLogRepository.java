package at.htl.admin.repository;

import at.htl.admin.entity.AuditLogEntity;
import io.quarkus.hibernate.orm.panache.PanacheRepositoryBase;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.persistence.TypedQuery;

import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

@ApplicationScoped
public class AuditLogRepository implements PanacheRepositoryBase<AuditLogEntity, UUID> {

    /** Filter of the audit event list. Null fields do not restrict; scope fields are set by the service, never by the request. */
    public record Filter(
            UUID storeId,
            UUID regionId,
            String entityType,
            String action,
            String actorPrefix,
            Instant from,
            Instant to,
            boolean adminOnlyHidden
    ) {
    }

    /** Keyset position: the last row of the previous page. */
    public record Cursor(Instant createdAt, UUID id) {
    }

    public List<AuditLogEntity> listByEntity(String entityType, UUID entityId) {
        return list("entityType = ?1 and entityId = ?2 order by createdAt desc", entityType, entityId);
    }

    public List<AuditLogEntity> listRecent(int limit) {
        return find("order by createdAt desc").page(0, Math.max(1, limit)).list();
    }

    /** Newest entries of one store (all entity types that carry the store), newest first. */
    public List<AuditLogEntity> listForStore(UUID storeId, int limit) {
        return find("storeId = ?1 order by createdAt desc, id desc", storeId).page(0, Math.max(1, limit)).list();
    }

    /** Escape character used for the LIKE prefix of the actor filter. */
    static final char LIKE_ESCAPE = '!';

    /** {@code fetch} rows after {@code cursor} (exclusive), newest first, ties broken by id. */
    public List<AuditLogEntity> listPage(Filter filter, Cursor cursor, int fetch) {
        StringBuilder hql = new StringBuilder("from AuditLogEntity a where 1 = 1");
        Map<String, Object> params = new HashMap<>();
        if (filter.storeId() != null) {
            hql.append(" and a.storeId = :storeId");
            params.put("storeId", filter.storeId());
        }
        if (filter.regionId() != null) {
            hql.append(" and a.regionId = :regionId");
            params.put("regionId", filter.regionId());
        }
        if (filter.entityType() != null) {
            hql.append(" and a.entityType = :entityType");
            params.put("entityType", filter.entityType());
        }
        if (filter.action() != null) {
            hql.append(" and a.action = :action");
            params.put("action", filter.action());
        }
        if (filter.actorPrefix() != null) {
            hql.append(" and lower(a.actorLabel) like :actor escape '").append(LIKE_ESCAPE).append("'");
            params.put("actor", escapeLike(filter.actorPrefix().toLowerCase()) + "%");
        }
        if (filter.from() != null) {
            hql.append(" and a.createdAt >= :from");
            params.put("from", filter.from());
        }
        if (filter.to() != null) {
            hql.append(" and a.createdAt < :to");
            params.put("to", filter.to());
        }
        if (filter.adminOnlyHidden()) {
            hql.append(" and (a.storeId is not null or a.regionId is not null) and a.entityType <> 'USER_ACCESS'");
        }
        if (cursor != null) {
            hql.append(" and (a.createdAt < :cursorTime or (a.createdAt = :cursorTime and a.id < :cursorId))");
            params.put("cursorTime", cursor.createdAt());
            params.put("cursorId", cursor.id());
        }
        hql.append(" order by a.createdAt desc, a.id desc");
        TypedQuery<AuditLogEntity> query = getEntityManager().createQuery(hql.toString(), AuditLogEntity.class);
        params.forEach(query::setParameter);
        return query.setMaxResults(fetch).getResultList();
    }

    public Optional<AuditLogEntity> findScoped(UUID id) {
        return findByIdOptional(id);
    }

    static String escapeLike(String value) {
        StringBuilder out = new StringBuilder(value.length() + 4);
        for (char c : value.toCharArray()) {
            if (c == LIKE_ESCAPE || c == '%' || c == '_') {
                out.append(LIKE_ESCAPE);
            }
            out.append(c);
        }
        return out.toString();
    }
}
