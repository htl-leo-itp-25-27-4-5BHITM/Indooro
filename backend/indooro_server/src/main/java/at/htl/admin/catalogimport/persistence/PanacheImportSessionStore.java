package at.htl.admin.catalogimport.persistence;

import at.htl.admin.catalogimport.ApplyRequest;
import at.htl.admin.catalogimport.ApplyResult;
import at.htl.admin.catalogimport.ApplyStatus;
import at.htl.admin.catalogimport.ImportAction;
import at.htl.admin.catalogimport.ImportOptions;
import at.htl.admin.catalogimport.ImportRow;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.catalogimport.ImportSessionStore;
import at.htl.admin.catalogimport.ImportSummary;
import at.htl.admin.catalogimport.ProductData;
import at.htl.admin.catalogimport.ReasonCode;
import at.htl.admin.catalogimport.RollbackResult;
import at.htl.admin.catalogimport.SessionStatus;
import at.htl.model.Product;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.persistence.LockModeType;
import jakarta.transaction.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

/** PostgreSQL implementation of {@link ImportSessionStore}. Each method is one transaction. */
@ApplicationScoped
public class PanacheImportSessionStore implements ImportSessionStore {

    private static final int FLUSH_EVERY = 500;

    @Inject
    EntityManager em;

    @Inject
    ObjectMapper mapper;

    @Override
    @Transactional
    public void create(ImportSession session, List<ImportRow> rows) {
        em.persist(toEntity(session, new ImportSessionEntity()));
        em.flush();
        int n = 0;
        for (ImportRow row : rows) {
            em.persist(toEntity(row));
            if (++n % FLUSH_EVERY == 0) {
                em.flush();
                em.clear();
            }
        }
        em.flush();
    }

    @Override
    @Transactional
    public Optional<ImportSession> find(UUID storeId, UUID sessionId) {
        ImportSessionEntity entity = em.find(ImportSessionEntity.class, sessionId);
        return entity == null || !entity.storeId.equals(storeId) ? Optional.empty() : Optional.of(toSession(entity));
    }

    @Override
    @Transactional
    public Optional<ImportSession> findByIdempotencyKey(UUID storeId, String key) {
        return em.createQuery("from ImportSessionEntity s where s.storeId = :store and s.idempotencyKey = :key", ImportSessionEntity.class)
                .setParameter("store", storeId).setParameter("key", key).getResultStream().findFirst().map(this::toSession);
    }

    @Override
    @Transactional
    public Optional<ImportSession> findOpenByRowsHash(UUID storeId, String rowsSha256, Instant now) {
        return em.createQuery("from ImportSessionEntity s where s.storeId = :store and s.status = 'OPEN' and s.rowsSha256 = :hash "
                        + "and s.expiresAt > :now order by s.createdAt desc", ImportSessionEntity.class)
                .setParameter("store", storeId).setParameter("hash", rowsSha256).setParameter("now", now)
                .setMaxResults(1).getResultStream().findFirst().map(this::toSession);
    }

    @Override
    @Transactional
    public List<ImportSession> list(UUID storeId, int limit) {
        return em.createQuery("from ImportSessionEntity s where s.storeId = :store order by s.createdAt desc", ImportSessionEntity.class)
                .setParameter("store", storeId).setMaxResults(limit).getResultList().stream().map(this::toSession).toList();
    }

    @Override
    @Transactional
    public List<ImportSession> listOpen(UUID storeId) {
        return em.createQuery("from ImportSessionEntity s where s.storeId = :store and s.status = 'OPEN' order by s.createdAt asc",
                        ImportSessionEntity.class)
                .setParameter("store", storeId).getResultList().stream().map(this::toSession).toList();
    }

    @Override
    @Transactional
    public Optional<ImportSession> newestApplied(UUID storeId) {
        return em.createQuery("from ImportSessionEntity s where s.storeId = :store and s.appliedAt is not null "
                        + "order by s.appliedAt desc", ImportSessionEntity.class)
                .setParameter("store", storeId).setMaxResults(1).getResultStream().findFirst().map(this::toSession);
    }

    @Override
    @Transactional
    public void update(ImportSession session) {
        ImportSessionEntity entity = em.find(ImportSessionEntity.class, session.id);
        if (entity != null) {
            toEntity(session, entity);
        }
    }

    @Override
    @Transactional
    public boolean beginApply(UUID storeId, UUID sessionId, ApplyRequest request, Instant now, Instant staleBefore) {
        ImportSessionEntity entity = em.find(ImportSessionEntity.class, sessionId, LockModeType.PESSIMISTIC_WRITE);
        if (entity == null || !entity.storeId.equals(storeId)) {
            return false;
        }
        boolean allowed = "OPEN".equals(entity.status) || "APPLY_PARTIAL".equals(entity.status)
                || ("APPLYING".equals(entity.status) && entity.updatedAt.isBefore(staleBefore));
        if (!allowed) {
            return false;
        }
        // a session whose worker died keeps APPLYING until someone resumes it; park such sessions of the store
        em.createQuery("update ImportSessionEntity s set s.status = 'APPLY_PARTIAL' where s.storeId = :store and s.id <> :id "
                        + "and s.status = 'APPLYING' and s.updatedAt < :stale")
                .setParameter("store", storeId).setParameter("id", sessionId).setParameter("stale", staleBefore).executeUpdate();
        Long running = em.createQuery("select count(s) from ImportSessionEntity s where s.storeId = :store and s.id <> :id "
                        + "and s.status = 'APPLYING'", Long.class)
                .setParameter("store", storeId).setParameter("id", sessionId).getSingleResult();
        if (running > 0) {
            return false;
        }
        entity.status = "APPLYING";
        entity.applyRequest = mapper.valueToTree(request);
        entity.updatedAt = now;
        em.flush();
        return true;
    }

    @Override
    @Transactional
    public RowPage rows(UUID sessionId, ImportAction action, String reasonCode, int page, int size) {
        StringBuilder where = new StringBuilder("r.sessionId = :s");
        if (action != null) {
            where.append(" and r.action = :a");
        }
        if (reasonCode != null) {
            where.append(" and r.reasonCode = :c");
        }
        var query = em.createQuery("from ImportRowEntity r where " + where + " order by r.rowNo", ImportRowEntity.class);
        var count = em.createQuery("select count(r) from ImportRowEntity r where " + where, Long.class);
        for (var q : List.of(query, count)) {
            q.setParameter("s", sessionId);
            if (action != null) {
                q.setParameter("a", action.name());
            }
            if (reasonCode != null) {
                q.setParameter("c", reasonCode);
            }
        }
        List<ImportRow> rows = query.setFirstResult(page * size).setMaxResults(size).getResultList().stream().map(this::toRow).toList();
        return new RowPage(rows, count.getSingleResult());
    }

    @Override
    @Transactional
    public List<ImportRow> rowsAfter(UUID sessionId, Set<ImportAction> actions, Set<ApplyStatus> statuses, int afterRowNo, int limit) {
        return em.createQuery("from ImportRowEntity r where r.sessionId = :s and r.rowNo > :after and r.action in :actions "
                        + "and r.applyStatus in :statuses order by r.rowNo", ImportRowEntity.class)
                .setParameter("s", sessionId).setParameter("after", afterRowNo)
                .setParameter("actions", names(actions)).setParameter("statuses", names(statuses))
                .setMaxResults(limit).getResultList().stream().map(this::toRow).toList();
    }

    @Override
    @Transactional
    public void updateRows(List<ImportRow> rows) {
        for (ImportRow row : rows) {
            em.merge(toEntity(row));
        }
        em.flush();
    }

    @Override
    @Transactional
    public Map<ApplyStatus, Integer> countByStatus(UUID sessionId, Set<ImportAction> actions) {
        Map<ApplyStatus, Integer> counts = new EnumMap<>(ApplyStatus.class);
        List<Object[]> result = em.createQuery("select r.applyStatus, count(r) from ImportRowEntity r where r.sessionId = :s "
                        + "and r.action in :actions group by r.applyStatus", Object[].class)
                .setParameter("s", sessionId).setParameter("actions", names(actions)).getResultList();
        for (Object[] line : result) {
            counts.put(ApplyStatus.valueOf((String) line[0]), ((Long) line[1]).intValue());
        }
        return counts;
    }

    @Override
    @Transactional
    public void saveSnapshot(UUID sessionId, List<Product> products) {
        ImportSnapshotEntity entity = em.find(ImportSnapshotEntity.class, sessionId);
        if (entity == null) {
            entity = new ImportSnapshotEntity();
            entity.sessionId = sessionId;
            entity.createdAt = Instant.now();
        }
        entity.products = mapper.valueToTree(products);
        em.merge(entity);
    }

    @Override
    @Transactional
    public Optional<List<Product>> snapshot(UUID sessionId) {
        ImportSnapshotEntity entity = em.find(ImportSnapshotEntity.class, sessionId);
        if (entity == null) {
            return Optional.empty();
        }
        return Optional.of(mapper.convertValue(entity.products, new TypeReference<List<Product>>() { }));
    }

    // ------------------------------------------------------------ mapping

    private static <E extends Enum<E>> List<String> names(Set<E> values) {
        return values.stream().map(Enum::name).collect(Collectors.toCollection(ArrayList::new));
    }

    private ImportSessionEntity toEntity(ImportSession s, ImportSessionEntity e) {
        e.id = s.id;
        e.storeId = s.storeId;
        e.storeCode = s.storeCode;
        e.status = s.status.name();
        e.sourceFileName = s.sourceFileName == null ? null : s.sourceFileName.substring(0, Math.min(255, s.sourceFileName.length()));
        e.sourceSha256 = s.sourceSha256 == null ? null : s.sourceSha256.substring(0, Math.min(64, s.sourceSha256.length()));
        e.rowsSha256 = s.rowsSha256;
        e.idempotencyKey = s.idempotencyKey;
        e.layoutVersionId = s.layoutVersionId;
        e.baseHash = s.baseHash;
        e.baseProductCount = s.baseProductCount;
        e.options = json(s.options);
        e.summary = json(s.summary);
        e.applyRequest = json(s.applyRequest);
        e.applyResult = json(s.applyResult);
        e.rollbackResult = json(s.rollbackResult);
        e.createdByRole = s.createdByRole;
        e.createdByLabel = s.createdByLabel;
        e.createdAt = s.createdAt;
        e.updatedAt = s.updatedAt;
        e.appliedAt = s.appliedAt;
        e.rolledBackAt = s.rolledBackAt;
        e.expiresAt = s.expiresAt;
        return e;
    }

    private ImportSession toSession(ImportSessionEntity e) {
        ImportSession s = new ImportSession();
        s.id = e.id;
        s.storeId = e.storeId;
        s.storeCode = e.storeCode;
        s.status = SessionStatus.valueOf(e.status);
        s.sourceFileName = e.sourceFileName;
        s.sourceSha256 = e.sourceSha256;
        s.rowsSha256 = e.rowsSha256;
        s.idempotencyKey = e.idempotencyKey;
        s.layoutVersionId = e.layoutVersionId;
        s.baseHash = e.baseHash;
        s.baseProductCount = e.baseProductCount;
        s.options = read(e.options, ImportOptions.class, ImportOptions.NONE);
        s.summary = read(e.summary, ImportSummary.class, null);
        s.applyRequest = read(e.applyRequest, ApplyRequest.class, null);
        s.applyResult = read(e.applyResult, ApplyResult.class, null);
        s.rollbackResult = read(e.rollbackResult, RollbackResult.class, null);
        s.createdByRole = e.createdByRole;
        s.createdByLabel = e.createdByLabel;
        s.createdAt = e.createdAt;
        s.updatedAt = e.updatedAt;
        s.appliedAt = e.appliedAt;
        s.rolledBackAt = e.rolledBackAt;
        s.expiresAt = e.expiresAt;
        return s;
    }

    private ImportRowEntity toEntity(ImportRow r) {
        ImportRowEntity e = new ImportRowEntity();
        e.sessionId = r.sessionId;
        e.rowNo = r.rowNo;
        e.sourceLine = r.sourceLine;
        e.productId = r.productId;
        e.action = r.action.name();
        e.reasonCode = r.reasonCode == null ? null : r.reasonCode.name();
        e.reasonText = r.reasonText;
        e.payload = json(r.payload);
        e.before = json(r.before);
        e.applyStatus = r.applyStatus.name();
        e.applyReason = r.applyReason == null ? null : r.applyReason.substring(0, Math.min(500, r.applyReason.length()));
        e.postApplyDocumentHash = r.postApplyHash;
        return e;
    }

    private ImportRow toRow(ImportRowEntity e) {
        ImportRow r = new ImportRow();
        r.sessionId = e.sessionId;
        r.rowNo = e.rowNo;
        r.sourceLine = e.sourceLine;
        r.productId = e.productId;
        r.action = ImportAction.valueOf(e.action);
        r.reasonCode = e.reasonCode == null ? null : ReasonCode.valueOf(e.reasonCode);
        r.reasonText = e.reasonText;
        r.payload = read(e.payload, ProductData.class, null);
        r.before = read(e.before, Product.class, null);
        r.applyStatus = ApplyStatus.valueOf(e.applyStatus);
        r.applyReason = e.applyReason;
        r.postApplyHash = e.postApplyDocumentHash;
        return r;
    }

    private JsonNode json(Object value) {
        return value == null ? null : mapper.valueToTree(value);
    }

    private <T> T read(JsonNode node, Class<T> type, T fallback) {
        if (node == null || node.isNull()) {
            return fallback;
        }
        try {
            return mapper.treeToValue(node, type);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Stored import JSON is unreadable", e);
        }
    }
}
