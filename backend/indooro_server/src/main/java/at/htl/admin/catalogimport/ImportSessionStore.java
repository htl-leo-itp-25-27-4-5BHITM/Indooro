package at.htl.admin.catalogimport;

import at.htl.model.Product;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/** Persistence port of import sessions. Implemented on PostgreSQL (Panache) and in memory for tests. */
public interface ImportSessionStore {

    record RowPage(List<ImportRow> rows, long total) {
    }

    void create(ImportSession session, List<ImportRow> rows);

    Optional<ImportSession> find(UUID storeId, UUID sessionId);

    Optional<ImportSession> findByIdempotencyKey(UUID storeId, String key);

    Optional<ImportSession> findOpenByRowsHash(UUID storeId, String rowsSha256, Instant now);

    /** Newest first. */
    List<ImportSession> list(UUID storeId, int limit);

    /** OPEN sessions of the store, oldest first. */
    List<ImportSession> listOpen(UUID storeId);

    /** The session of the store with the newest {@code appliedAt}, in any status that has been applied. */
    Optional<ImportSession> newestApplied(UUID storeId);

    void update(ImportSession session);

    /**
     * Moves the session to APPLYING when it is OPEN, APPLY_PARTIAL, or APPLYING with {@code updatedAt} before
     * {@code staleBefore}, and no other session of the store is APPLYING. Returns false otherwise.
     */
    boolean beginApply(UUID storeId, UUID sessionId, ApplyRequest request, Instant now, Instant staleBefore);

    RowPage rows(UUID sessionId, ImportAction action, String reasonCode, int page, int size);

    /** Rows with {@code rowNo > afterRowNo} in row order, restricted to actions and statuses, at most {@code limit}. */
    List<ImportRow> rowsAfter(UUID sessionId, Set<ImportAction> actions, Set<ApplyStatus> statuses, int afterRowNo, int limit);

    void updateRows(List<ImportRow> rows);

    Map<ApplyStatus, Integer> countByStatus(UUID sessionId, Set<ImportAction> actions);

    void saveSnapshot(UUID sessionId, List<Product> products);

    Optional<List<Product>> snapshot(UUID sessionId);
}
