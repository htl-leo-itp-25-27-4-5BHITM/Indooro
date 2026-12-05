package at.htl.admin.catalogimport;

import at.htl.model.Product;
import jakarta.annotation.Priority;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.inject.Alternative;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/** In-memory session store for the default (database-free) test suite; also replaces the Panache store in Quarkus tests. */
@Alternative
@Priority(1)
@ApplicationScoped
public class InMemoryImportSessionStore implements ImportSessionStore {

    private final Map<UUID, ImportSession> sessions = new LinkedHashMap<>();
    private final Map<UUID, List<ImportRow>> rows = new HashMap<>();
    private final Map<UUID, List<Product>> snapshots = new HashMap<>();

    public synchronized void clear() {
        sessions.clear();
        rows.clear();
        snapshots.clear();
    }

    @Override
    public synchronized void create(ImportSession session, List<ImportRow> newRows) {
        sessions.put(session.id, session.copy());
        rows.put(session.id, new ArrayList<>(newRows.stream().map(ImportRow::copy).toList()));
    }

    @Override
    public synchronized Optional<ImportSession> find(UUID storeId, UUID sessionId) {
        return Optional.ofNullable(sessions.get(sessionId)).filter(s -> s.storeId.equals(storeId)).map(ImportSession::copy);
    }

    @Override
    public synchronized Optional<ImportSession> findByIdempotencyKey(UUID storeId, String key) {
        return sessions.values().stream().filter(s -> s.storeId.equals(storeId) && key.equals(s.idempotencyKey))
                .findFirst().map(ImportSession::copy);
    }

    @Override
    public synchronized Optional<ImportSession> findOpenByRowsHash(UUID storeId, String rowsSha256, Instant now) {
        return sessions.values().stream().filter(s -> s.storeId.equals(storeId) && s.status == SessionStatus.OPEN
                && s.rowsSha256.equals(rowsSha256) && s.expiresAt.isAfter(now)).findFirst().map(ImportSession::copy);
    }

    @Override
    public synchronized List<ImportSession> list(UUID storeId, int limit) {
        return sessions.values().stream().filter(s -> s.storeId.equals(storeId))
                .sorted(Comparator.comparing((ImportSession s) -> s.createdAt).reversed()).limit(limit).map(ImportSession::copy).toList();
    }

    @Override
    public synchronized List<ImportSession> listOpen(UUID storeId) {
        return sessions.values().stream().filter(s -> s.storeId.equals(storeId) && s.status == SessionStatus.OPEN)
                .sorted(Comparator.comparing((ImportSession s) -> s.createdAt)).map(ImportSession::copy).toList();
    }

    @Override
    public synchronized Optional<ImportSession> newestApplied(UUID storeId) {
        return sessions.values().stream().filter(s -> s.storeId.equals(storeId) && s.appliedAt != null)
                .max(Comparator.comparing((ImportSession s) -> s.appliedAt)).map(ImportSession::copy);
    }

    @Override
    public synchronized void update(ImportSession session) {
        sessions.put(session.id, session.copy());
    }

    @Override
    public synchronized boolean beginApply(UUID storeId, UUID sessionId, ApplyRequest request, Instant now, Instant staleBefore) {
        ImportSession s = sessions.get(sessionId);
        if (s == null || !s.storeId.equals(storeId)) {
            return false;
        }
        boolean allowed = s.status == SessionStatus.OPEN || s.status == SessionStatus.APPLY_PARTIAL
                || (s.status == SessionStatus.APPLYING && s.updatedAt.isBefore(staleBefore));
        boolean otherRunning = sessions.values().stream().anyMatch(o -> o != s && o.storeId.equals(storeId)
                && o.status == SessionStatus.APPLYING && !o.updatedAt.isBefore(staleBefore));
        if (!allowed || otherRunning) {
            return false;
        }
        s.status = SessionStatus.APPLYING;
        s.applyRequest = request;
        s.updatedAt = now;
        return true;
    }

    @Override
    public synchronized RowPage rows(UUID sessionId, ImportAction action, String reasonCode, int page, int size) {
        List<ImportRow> all = rows.getOrDefault(sessionId, List.of()).stream()
                .filter(r -> action == null || r.action == action)
                .filter(r -> reasonCode == null || (r.reasonCode != null && r.reasonCode.name().equals(reasonCode)))
                .sorted(Comparator.comparingInt((ImportRow r) -> r.rowNo)).toList();
        int from = Math.min(all.size(), page * size);
        return new RowPage(all.subList(from, Math.min(all.size(), from + size)).stream().map(ImportRow::copy).toList(), all.size());
    }

    @Override
    public synchronized List<ImportRow> rowsAfter(UUID sessionId, Set<ImportAction> actions, Set<ApplyStatus> statuses,
                                                  int afterRowNo, int limit) {
        return rows.getOrDefault(sessionId, List.of()).stream()
                .filter(r -> r.rowNo > afterRowNo && actions.contains(r.action) && statuses.contains(r.applyStatus))
                .sorted(Comparator.comparingInt((ImportRow r) -> r.rowNo)).limit(limit).map(ImportRow::copy).toList();
    }

    @Override
    public synchronized void updateRows(List<ImportRow> updated) {
        for (ImportRow update : updated) {
            List<ImportRow> list = rows.get(update.sessionId);
            for (int i = 0; i < list.size(); i++) {
                if (list.get(i).rowNo == update.rowNo) {
                    list.set(i, update.copy());
                }
            }
        }
    }

    @Override
    public synchronized Map<ApplyStatus, Integer> countByStatus(UUID sessionId, Set<ImportAction> actions) {
        Map<ApplyStatus, Integer> counts = new EnumMap<>(ApplyStatus.class);
        for (ImportRow row : rows.getOrDefault(sessionId, List.of())) {
            if (actions.contains(row.action)) {
                counts.merge(row.applyStatus, 1, Integer::sum);
            }
        }
        return counts;
    }

    @Override
    public synchronized void saveSnapshot(UUID sessionId, List<Product> products) {
        snapshots.put(sessionId, List.copyOf(products));
    }

    @Override
    public synchronized Optional<List<Product>> snapshot(UUID sessionId) {
        return Optional.ofNullable(snapshots.get(sessionId));
    }
}
