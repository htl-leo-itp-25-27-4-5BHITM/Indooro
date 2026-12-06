package at.htl.admin.catalogimport;

import at.htl.admin.catalogimport.ActiveLayoutPort.ActiveLayout;
import at.htl.admin.catalogimport.CatalogReadPort.CatalogTooLargeException;
import at.htl.admin.catalogimport.CatalogReadPort.CatalogUnavailableException;
import at.htl.admin.catalogimport.CatalogWritePort.WriteOutcome;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.StoreWriteLock;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.context.ManagedExecutor;
import org.jboss.logging.Logger;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.Executor;
import java.util.concurrent.RejectedExecutionException;

/**
 * Import sessions: server-side preview, confirmed asynchronous apply, resume and rollback
 * (design decisions 2 and 5 to 7 of add-catalog-import-sessions).
 */
@ApplicationScoped
public class CatalogImportService {

    private static final Logger LOG = Logger.getLogger(CatalogImportService.class);

    public static final int MAX_ROWS = 10_000;
    public static final int MAX_PAGE_SIZE = 200;
    public static final int MAX_OPEN_SESSIONS = 3;
    public static final int BATCH_SIZE = 500;
    public static final Duration OPEN_TTL = Duration.ofHours(24);
    public static final Duration HEARTBEAT_TIMEOUT = Duration.ofMinutes(10);
    /** Provisional: removing more than this share of the catalogue needs confirmMassRemoval. */
    public static final double MASS_REMOVAL_SHARE = 0.5;

    private static final Set<ApplyStatus> TODO = EnumSet.of(ApplyStatus.PENDING, ApplyStatus.FAILED);
    private static final Set<ApplyStatus> UNKNOWN = EnumSet.of(ApplyStatus.UNKNOWN);
    private static final Set<ApplyStatus> SAVED = EnumSet.of(ApplyStatus.SAVED);

    /** {@code preRejections}: reasons raised by the row source, key = index in {@code rows} (Belegplan import). */
    public record CreateRequest(String fileName, String fileSha256, List<IncomingRow> rows, ImportOptions options,
                                Map<Integer, Reason> preRejections) {
        public CreateRequest(String fileName, String fileSha256, List<IncomingRow> rows, ImportOptions options) {
            this(fileName, fileSha256, rows, options, Map.of());
        }
    }

    /** replay = the response repeats an existing session (HTTP 200, Idempotent-Replay: true). */
    public record Outcome(ImportSession session, boolean replay) {
    }

    private final ImportSessionStore store;
    private final CatalogReadPort reader;
    private final CatalogWritePort writer;
    private final ActiveLayoutPort layouts;
    private final StoreWriteLock lock;
    private final ImportAuditSink audit;
    private final Executor executor;
    private final Clock clock;

    @Inject
    public CatalogImportService(ImportSessionStore store, CatalogReadPort reader, CatalogWritePort writer,
                                ActiveLayoutPort layouts, StoreWriteLock lock, ImportAuditSink audit,
                                ManagedExecutor executor) {
        this(store, reader, writer, layouts, lock, audit, (Executor) executor, Clock.systemUTC());
    }

    public CatalogImportService(ImportSessionStore store, CatalogReadPort reader, CatalogWritePort writer,
                                ActiveLayoutPort layouts, StoreWriteLock lock, ImportAuditSink audit,
                                Executor executor, Clock clock) {
        this.store = store;
        this.reader = reader;
        this.writer = writer;
        this.layouts = layouts;
        this.lock = lock;
        this.audit = audit;
        this.executor = executor;
        this.clock = clock;
    }

    // ---------------------------------------------------------------- create

    public Outcome create(ResolvedStore target, CreateRequest request, String idempotencyKey, CurrentAdminUser actor) {
        List<IncomingRow> rows = request.rows() == null ? List.of() : request.rows();
        if (rows.isEmpty()) {
            throw ImportException.badRequest("ROWS_MISSING", "Keine Zeilen übergeben.");
        }
        if (rows.size() > MAX_ROWS) {
            throw ImportException.badRequest("TOO_MANY_ROWS", "Maximal " + MAX_ROWS + " Zeilen pro Import.");
        }
        Instant now = clock.instant();
        String rowsHash = CatalogHash.rows(rows);

        if (idempotencyKey != null) {
            Optional<ImportSession> existing = store.findByIdempotencyKey(target.id(), idempotencyKey);
            if (existing.isPresent()) {
                if (existing.get().rowsSha256.equals(rowsHash)) {
                    return new Outcome(expireIfDue(existing.get()), true);
                }
                throw ImportException.conflict("IDEMPOTENCY_KEY_REUSED",
                        "Idempotency-Key wurde bereits für andere Zeilen verwendet.");
            }
        } else {
            Optional<ImportSession> open = store.findOpenByRowsHash(target.id(), rowsHash, now);
            if (open.isPresent()) {
                return new Outcome(open.get(), true);
            }
        }

        ActiveLayout layout = layouts.find(target.id()).orElseThrow(() -> ImportException.conflict("NO_ACTIVE_LAYOUT",
                "Der Markt hat kein aktives Layout. Zuerst ein Layout veröffentlichen."));
        List<Product> existing = readCatalog(target);
        ImportOptions options = request.options() == null ? ImportOptions.NONE : request.options();
        ImportPlan plan = CatalogImportPlanner.plan(rows, existing, LayoutCodeChecker.fromLayout(layout.layoutJson()),
                request.preRejections() == null ? Map.of() : request.preRejections(), options.missingScope());

        // at most MAX_OPEN_SESSIONS stay open: discard the oldest ones to make room
        List<ImportSession> open = store.listOpen(target.id());
        for (int i = 0; i <= open.size() - MAX_OPEN_SESSIONS; i++) {
            ImportSession oldest = open.get(i);
            oldest.status = SessionStatus.DISCARDED;
            oldest.updatedAt = now;
            store.update(oldest);
        }

        ImportSession session = new ImportSession();
        session.id = UUID.randomUUID();
        session.storeId = target.id();
        session.storeCode = target.storeCode();
        session.status = SessionStatus.OPEN;
        session.sourceFileName = request.fileName();
        session.sourceSha256 = request.fileSha256();
        session.rowsSha256 = rowsHash;
        session.idempotencyKey = idempotencyKey;
        session.layoutVersionId = layout.versionId();
        session.baseHash = CatalogHash.catalog(existing);
        session.baseProductCount = existing.size();
        session.options = options;
        session.summary = plan.summary();
        session.createdByRole = actor == null ? null : actor.role().value();
        session.createdByLabel = actor == null ? null : actor.username();
        session.createdAt = now;
        session.updatedAt = now;
        session.expiresAt = now.plus(OPEN_TTL);
        List<ImportRow> stored = new ArrayList<>(plan.rows().size());
        for (PlannedRow planned : plan.rows()) {
            stored.add(ImportRow.of(session.id, planned));
        }
        try {
            store.create(session, stored);
        } catch (RuntimeException failure) {
            // a parallel request with the same key won the unique index: answer with its session instead of a 500
            Optional<ImportSession> winner = idempotencyKey == null ? Optional.empty() : store.findByIdempotencyKey(target.id(), idempotencyKey);
            if (winner.isPresent() && winner.get().rowsSha256.equals(rowsHash)) {
                return new Outcome(winner.get(), true);
            }
            throw failure;
        }
        audit(actor, session, "IMPORT_SESSION_CREATE", "Import-Sitzung angelegt", summaryMap(session));
        return new Outcome(session, false);
    }

    // ---------------------------------------------------------------- read

    public ImportSession get(UUID storeId, UUID sessionId) {
        return expireIfDue(require(storeId, sessionId));
    }

    public List<ImportSession> list(UUID storeId) {
        return store.list(storeId, 20);
    }

    public ImportSessionStore.RowPage rows(UUID storeId, UUID sessionId, ImportAction action, String reason, int page, int size) {
        require(storeId, sessionId);
        return store.rows(sessionId, action, reason, Math.max(0, page), Math.min(Math.max(1, size), MAX_PAGE_SIZE));
    }

    /** Progress over the rows the session writes. */
    public Map<String, Integer> progress(ImportSession session) {
        Set<ImportAction> actions = writeActions(session);
        Map<ApplyStatus, Integer> counts = store.countByStatus(session.id, actions);
        Map<String, Integer> result = new LinkedHashMap<>();
        int total = 0;
        for (ApplyStatus status : ApplyStatus.values()) {
            int count = counts.getOrDefault(status, 0);
            result.put(status.name().toLowerCase(), count);
            total += count;
        }
        result.put("total", total);
        return result;
    }

    // ---------------------------------------------------------------- discard

    public void discard(UUID storeId, UUID sessionId, CurrentAdminUser actor) {
        ImportSession session = get(storeId, sessionId);
        if (session.status != SessionStatus.OPEN) {
            throw ImportException.conflict("SESSION_NOT_OPEN", "Nur offene Sitzungen können verworfen werden.");
        }
        session.status = SessionStatus.DISCARDED;
        session.updatedAt = clock.instant();
        store.update(session);
        audit(actor, session, "IMPORT_SESSION_DISCARD", "Import-Sitzung verworfen", summaryMap(session));
    }

    // ---------------------------------------------------------------- apply

    /** Validates, locks, snapshots and starts the worker. Returns the session (APPLYING), or the stored result of an APPLIED one. */
    public Outcome apply(ResolvedStore target, UUID sessionId, ApplyRequest request, CurrentAdminUser actor) {
        ImportSession session = get(target.id(), sessionId);
        Instant now = clock.instant();
        switch (session.status) {
            case APPLIED:
                return new Outcome(session, true);
            case APPLYING:
                if (session.updatedAt.isAfter(now.minus(HEARTBEAT_TIMEOUT))) {
                    return new Outcome(session, true);
                }
                break;
            case OPEN:
            case APPLY_PARTIAL:
                break;
            case STALE:
                throw ImportException.conflict("SESSION_STALE", "Der Markt wurde seit der Vorschau geändert. Neue Vorschau erstellen.");
            case EXPIRED:
                throw ImportException.conflict("SESSION_EXPIRED", "Die Sitzung ist abgelaufen. Neue Vorschau erstellen.");
            default:
                throw ImportException.conflict("SESSION_NOT_APPLICABLE", "Die Sitzung kann nicht angewendet werden (" + session.status + ").");
        }

        ApplyRequest effective = effective(session, request);
        ImportSummary summary = session.summary;
        if (summary.rejected() > 0 && !Boolean.TRUE.equals(effective.skipRejected())) {
            throw ImportException.conflict("REJECTED_ROWS_PRESENT",
                    summary.rejected() + " abgelehnte Zeilen. Beheben oder \"abgelehnte überspringen\" wählen.");
        }
        if (summary.changed() > 0 && !Integer.valueOf(summary.changed()).equals(request.confirmChanged())) {
            throw ImportException.conflict("CONFIRMATION_MISMATCH",
                    "confirmChanged muss der Anzahl geänderter Produkte (" + summary.changed() + ") entsprechen.");
        }
        boolean remove = Boolean.TRUE.equals(effective.removeMissing());
        if (remove && session.options.removeMissingBlockedReason() != null) {
            throw ImportException.conflict(session.options.removeMissingBlockedReason(),
                    "Das PDF enthielt Zeilen, die nicht gelesen werden konnten oder ohne Kopfzeile standen. "
                            + "Entfernen fehlender Produkte ist gesperrt; ohne Entfernen anwenden oder die Datei korrigieren.");
        }
        if (remove) {
            int confirmed = request.confirmRemoved() == null ? 0 : request.confirmRemoved();
            if (confirmed != summary.missing()) {
                throw ImportException.conflict("CONFIRMATION_MISMATCH",
                        "confirmRemoved muss der Anzahl fehlender Produkte (" + summary.missing() + ") entsprechen.");
            }
            if (session.baseProductCount > 0 && summary.missing() > session.baseProductCount * MASS_REMOVAL_SHARE
                    && !Boolean.TRUE.equals(request.confirmMassRemoval())) {
                throw ImportException.conflict("MASS_REMOVAL_UNCONFIRMED",
                        "Mehr als die Hälfte des Sortiments würde entfernt. confirmMassRemoval ist erforderlich.");
            }
        }

        if (!lock.tryAcquireExclusive(target.id(), session.id, Duration.ofSeconds(5))) {
            throw ImportException.conflict("STORE_LOCKED", "Das Sortiment wird gerade geändert. Bitte später erneut versuchen.");
        }
        boolean handedOver = false;
        try {
            boolean first = session.status == SessionStatus.OPEN;
            if (first) {
                List<Product> current = readCatalog(target);
                ActiveLayout layout = layouts.find(target.id()).orElse(null);
                boolean layoutChanged = layout == null || !layout.versionId().equals(session.layoutVersionId);
                if (layoutChanged || !CatalogHash.catalog(current).equals(session.baseHash)) {
                    session.status = SessionStatus.STALE;
                    session.updatedAt = now;
                    store.update(session);
                    throw ImportException.conflict("SESSION_STALE",
                            "Das Sortiment oder das aktive Layout wurde seit der Vorschau geändert. Neue Vorschau erstellen.");
                }
                store.saveSnapshot(session.id, current);
            }
            if (!store.beginApply(target.id(), session.id, effective, now, now.minus(HEARTBEAT_TIMEOUT))) {
                throw ImportException.conflict("APPLY_IN_PROGRESS", "Für diesen Markt läuft bereits ein Import.");
            }
            ImportSession running = require(target.id(), session.id);
            if (running.appliedAt == null) {
                running.appliedAt = now;
                store.update(running);
            }
            audit(actor, running, "IMPORT_SESSION_APPLY", first ? "Import gestartet" : "Import fortgesetzt", summaryMap(running));
            try {
                executor.execute(() -> runApply(target, session.id, actor));
                handedOver = true;
            } catch (RejectedExecutionException rejected) {
                running.status = SessionStatus.APPLY_PARTIAL;
                store.update(running);
                throw ImportException.unavailable("WORKER_UNAVAILABLE", "Der Import konnte nicht gestartet werden.");
            }
            return new Outcome(running, false);
        } finally {
            if (!handedOver) {
                lock.releaseExclusive(target.id(), session.id);
            }
        }
    }

    /** Worker body: holds the store lock (taken by {@link #apply}) and releases it at the end. Public for tests. */
    public void runApply(ResolvedStore target, UUID sessionId, CurrentAdminUser actor) {
        ImportSession session = require(target.id(), sessionId);
        try {
            boolean readable = reconcileUnknown(target, session);
            if (readable) {
                processBatches(target, session);
            }
            finishApply(target, session, actor);
        } catch (RuntimeException failure) {
            LOG.error("Import apply failed unexpectedly", failure);
            session = require(target.id(), sessionId);
            session.status = SessionStatus.APPLY_PARTIAL;
            session.updatedAt = clock.instant();
            store.update(session);
        } finally {
            lock.releaseExclusive(target.id(), sessionId);
        }
    }

    private void processBatches(ResolvedStore target, ImportSession session) {
        Set<ImportAction> actions = writeActions(session);
        String storeId = target.id().toString();
        int after = 0;
        while (true) {
            List<ImportRow> batch = store.rowsAfter(session.id, actions, TODO, after, BATCH_SIZE);
            if (batch.isEmpty()) {
                return;
            }
            after = batch.get(batch.size() - 1).rowNo;
            Map<Integer, Product> current;
            try {
                current = reader.readByIds(target, batch.stream().map(r -> r.productId).toList());
            } catch (CatalogUnavailableException unavailable) {
                return; // rows stay PENDING; the session ends APPLY_PARTIAL and can be resumed
            }
            List<Product> toWrite = new ArrayList<>();
            List<ImportRow> writeRows = new ArrayList<>();
            List<Integer> toDelete = new ArrayList<>();
            List<ImportRow> deleteRows = new ArrayList<>();
            for (ImportRow row : batch) {
                Product now = current.get(row.productId);
                if (row.action == ImportAction.MISSING) {
                    if (now == null) {
                        markSaved(row, CatalogHash.ABSENT);
                    } else if (CatalogHash.document(now).equals(CatalogHash.document(row.before))) {
                        toDelete.add(row.productId);
                        deleteRows.add(row);
                    } else {
                        markConflict(row);
                    }
                    continue;
                }
                Product intended = row.payload.toProduct(storeId, target.storeCode());
                String intendedHash = CatalogHash.document(intended);
                if (now != null && CatalogHash.document(now).equals(intendedHash)) {
                    markSaved(row, intendedHash);
                } else if (preImageHolds(row, now)) {
                    toWrite.add(intended);
                    writeRows.add(row);
                } else {
                    markConflict(row);
                }
            }
            if (!toWrite.isEmpty()) {
                record(writer.upsert(target, toWrite), writeRows, toWrite.stream().map(CatalogHash::document).toList());
            }
            if (!toDelete.isEmpty()) {
                record(writer.delete(target, toDelete), deleteRows, java.util.Collections.nCopies(deleteRows.size(), CatalogHash.ABSENT));
            }
            store.updateRows(batch);
            session.updatedAt = clock.instant();
            store.update(session); // heartbeat
        }
    }

    private static boolean preImageHolds(ImportRow row, Product now) {
        if (row.action == ImportAction.NEW) {
            return now == null;
        }
        return now != null && CatalogHash.document(now).equals(CatalogHash.document(row.before));
    }

    private static void record(Map<Integer, WriteOutcome> outcomes, List<ImportRow> rows, List<String> hashes) {
        for (int i = 0; i < rows.size(); i++) {
            ImportRow row = rows.get(i);
            WriteOutcome outcome = outcomes.getOrDefault(row.productId, WriteOutcome.unknown("Kein Ergebnis vom Katalog."));
            row.applyStatus = outcome.status();
            row.applyReason = outcome.reason();
            row.postApplyHash = outcome.status() == ApplyStatus.SAVED ? hashes.get(i) : null;
        }
    }

    private static void markSaved(ImportRow row, String hash) {
        row.applyStatus = ApplyStatus.SAVED;
        row.applyReason = null;
        row.postApplyHash = hash;
    }

    private static void markConflict(ImportRow row) {
        row.applyStatus = ApplyStatus.FAILED;
        row.applyReason = "CONFLICT: Das Produkt wurde seit der Vorschau geändert und bleibt unverändert.";
        row.postApplyHash = null;
    }

    /**
     * Resolves UNKNOWN rows by reading the stored document: intended post-image means saved, unchanged pre-image
     * means retry (PENDING), anything else is a conflict. Returns false when a read was inconclusive.
     */
    private boolean reconcileUnknown(ResolvedStore target, ImportSession session) {
        Set<ImportAction> actions = writeActions(session);
        String storeId = target.id().toString();
        int after = 0;
        boolean conclusive = true;
        while (true) {
            List<ImportRow> batch = store.rowsAfter(session.id, actions, UNKNOWN, after, BATCH_SIZE);
            if (batch.isEmpty()) {
                return conclusive;
            }
            after = batch.get(batch.size() - 1).rowNo;
            Map<Integer, Product> current;
            try {
                current = reader.readByIds(target, batch.stream().map(r -> r.productId).toList());
            } catch (CatalogUnavailableException unavailable) {
                return false;
            }
            for (ImportRow row : batch) {
                Product now = current.get(row.productId);
                String nowHash = CatalogHash.document(now);
                String intendedHash = row.action == ImportAction.MISSING ? CatalogHash.ABSENT
                        : CatalogHash.document(row.payload.toProduct(storeId, target.storeCode()));
                if (nowHash.equals(intendedHash)) {
                    markSaved(row, intendedHash);
                } else if (preImageHolds(row, now) || (row.action == ImportAction.MISSING && now != null
                        && nowHash.equals(CatalogHash.document(row.before)))) {
                    row.applyStatus = ApplyStatus.PENDING;
                    row.applyReason = null;
                } else {
                    markConflict(row);
                }
            }
            store.updateRows(batch);
        }
    }

    private void finishApply(ResolvedStore target, ImportSession session, CurrentAdminUser actor) {
        ImportSession fresh = require(target.id(), session.id);
        Map<ApplyStatus, Integer> counts = store.countByStatus(fresh.id, writeActions(fresh));
        int failed = counts.getOrDefault(ApplyStatus.FAILED, 0);
        int unknown = counts.getOrDefault(ApplyStatus.UNKNOWN, 0);
        int pending = counts.getOrDefault(ApplyStatus.PENDING, 0);
        boolean complete = failed == 0 && unknown == 0 && pending == 0;
        int created = countSaved(fresh, ImportAction.NEW);
        int updated = countSaved(fresh, ImportAction.CHANGED);
        int removed = countSaved(fresh, ImportAction.MISSING);
        ImportSummary summary = fresh.summary;
        fresh.applyResult = new ApplyResult(created, updated, removed, summary.unchanged(), summary.rejected(),
                failed, unknown, pending, complete);
        fresh.status = complete ? SessionStatus.APPLIED : SessionStatus.APPLY_PARTIAL;
        fresh.updatedAt = clock.instant();
        store.update(fresh);
        Map<String, Object> after = summaryMap(fresh);
        after.put("applyResult", fresh.applyResult);
        audit(actor, fresh, "IMPORT_SESSION_APPLY_DONE", complete ? "Import abgeschlossen" : "Import teilweise abgeschlossen", after);
    }

    private int countSaved(ImportSession session, ImportAction action) {
        return store.countByStatus(session.id, EnumSet.of(action)).getOrDefault(ApplyStatus.SAVED, 0);
    }

    // ---------------------------------------------------------------- rollback

    public ImportSession rollback(ResolvedStore target, UUID sessionId, CurrentAdminUser actor) {
        ImportSession session = get(target.id(), sessionId);
        if (session.status == SessionStatus.ROLLED_BACK) {
            return session; // idempotent replay of the stored result
        }
        if (session.status != SessionStatus.APPLIED && session.status != SessionStatus.APPLY_PARTIAL) {
            throw ImportException.conflict("SESSION_NOT_ROLLBACKABLE", "Nur angewendete Sitzungen können zurückgenommen werden.");
        }
        Optional<ImportSession> newest = store.newestApplied(target.id());
        if (newest.isEmpty() || !newest.get().id.equals(session.id)) {
            throw ImportException.conflict("NOT_NEWEST_SESSION", "Nur der zuletzt angewendete Import kann rückgängig gemacht werden.");
        }
        if (!lock.tryAcquireExclusive(target.id(), session.id, Duration.ofSeconds(5))) {
            throw ImportException.conflict("STORE_LOCKED", "Das Sortiment wird gerade geändert. Bitte später erneut versuchen.");
        }
        try {
            if (!reconcileUnknown(target, session)
                    || store.countByStatus(session.id, writeActions(session)).getOrDefault(ApplyStatus.UNKNOWN, 0) > 0) {
                throw ImportException.unavailable("RECONCILE_INCONCLUSIVE",
                        "Der Zustand einzelner Produkte ist unklar. Rückgängig machen später erneut versuchen.");
            }
            RollbackResult result = restore(target, session);
            session.rollbackResult = result;
            session.status = SessionStatus.ROLLED_BACK;
            session.rolledBackAt = clock.instant();
            session.updatedAt = session.rolledBackAt;
            store.update(session);
            Map<String, Object> after = summaryMap(session);
            after.put("rollbackResult", result);
            audit(actor, session, "IMPORT_SESSION_ROLLBACK", "Import rückgängig gemacht: " + result.restored() + " wiederhergestellt, "
                    + result.deleted() + " entfernt, " + result.skipped().size() + " übersprungen", after);
            return session;
        } finally {
            lock.releaseExclusive(target.id(), session.id);
        }
    }

    private RollbackResult restore(ResolvedStore target, ImportSession session) {
        int restored = 0;
        int deleted = 0;
        List<RollbackResult.Skipped> skipped = new ArrayList<>();
        int after = 0;
        Set<ImportAction> actions = EnumSet.of(ImportAction.NEW, ImportAction.CHANGED, ImportAction.MISSING);
        while (true) {
            List<ImportRow> batch = store.rowsAfter(session.id, actions, SAVED, after, BATCH_SIZE);
            if (batch.isEmpty()) {
                return new RollbackResult(restored, deleted, List.copyOf(skipped));
            }
            after = batch.get(batch.size() - 1).rowNo;
            Map<Integer, Product> current = readOrFail(target, batch);
            List<Product> toIndex = new ArrayList<>();
            List<Integer> toDelete = new ArrayList<>();
            for (ImportRow row : batch) {
                String nowHash = CatalogHash.document(current.get(row.productId));
                if (!nowHash.equals(row.postApplyHash)) {
                    skipped.add(new RollbackResult.Skipped(row.productId,
                            "Das Produkt wurde nach dem Import geändert und bleibt unverändert."));
                } else if (row.action == ImportAction.NEW) {
                    toDelete.add(row.productId);
                } else {
                    toIndex.add(row.before);
                }
            }
            if (!toIndex.isEmpty()) {
                Map<Integer, WriteOutcome> outcomes = writer.upsert(target, toIndex);
                for (Product product : toIndex) {
                    WriteOutcome outcome = outcomes.get(product.getId());
                    if (outcome != null && outcome.status() == ApplyStatus.SAVED) {
                        restored++;
                    } else {
                        skipped.add(new RollbackResult.Skipped(product.getId(), "Schreiben fehlgeschlagen: "
                                + (outcome == null ? "kein Ergebnis" : outcome.reason())));
                    }
                }
            }
            if (!toDelete.isEmpty()) {
                Map<Integer, WriteOutcome> outcomes = writer.delete(target, toDelete);
                for (Integer id : toDelete) {
                    WriteOutcome outcome = outcomes.get(id);
                    if (outcome != null && outcome.status() == ApplyStatus.SAVED) {
                        deleted++;
                    } else {
                        skipped.add(new RollbackResult.Skipped(id, "Entfernen fehlgeschlagen: "
                                + (outcome == null ? "kein Ergebnis" : outcome.reason())));
                    }
                }
            }
        }
    }

    private Map<Integer, Product> readOrFail(ResolvedStore target, List<ImportRow> batch) {
        try {
            return reader.readByIds(target, batch.stream().map(r -> r.productId).toList());
        } catch (CatalogUnavailableException unavailable) {
            throw ImportException.unavailable("CATALOG_UNAVAILABLE", "Der Produktkatalog ist nicht erreichbar.");
        }
    }

    // ---------------------------------------------------------------- helpers

    private Set<ImportAction> writeActions(ImportSession session) {
        ApplyRequest request = session.applyRequest;
        boolean remove = request != null ? Boolean.TRUE.equals(request.removeMissing()) : session.options.removeMissingOrDefault();
        return remove ? EnumSet.of(ImportAction.NEW, ImportAction.CHANGED, ImportAction.MISSING)
                : EnumSet.of(ImportAction.NEW, ImportAction.CHANGED);
    }

    private static ApplyRequest effective(ImportSession session, ApplyRequest request) {
        return new ApplyRequest(
                request.removeMissing() != null ? request.removeMissing() : session.options.removeMissingOrDefault(),
                request.skipRejected() != null ? request.skipRejected() : session.options.skipRejectedOrDefault(),
                request.confirmChanged(), request.confirmRemoved(), request.confirmMassRemoval());
    }

    private List<Product> readCatalog(ResolvedStore target) {
        try {
            return reader.readOwnProducts(target);
        } catch (CatalogTooLargeException tooLarge) {
            throw ImportException.unprocessable("CATALOG_TOO_LARGE",
                    "Der Markt hat mehr als " + CatalogReadPort.MAX_PRODUCTS + " Produkte; Import über Sitzungen ist nicht möglich.");
        } catch (CatalogUnavailableException unavailable) {
            throw ImportException.unavailable("CATALOG_UNAVAILABLE", "Der Produktkatalog ist nicht erreichbar.");
        }
    }

    private ImportSession require(UUID storeId, UUID sessionId) {
        return store.find(storeId, sessionId).orElseThrow(() ->
                new ImportException(404, "SESSION_NOT_FOUND", "Import-Sitzung nicht gefunden."));
    }

    private ImportSession expireIfDue(ImportSession session) {
        if (session.status == SessionStatus.OPEN && session.expiresAt != null && !session.expiresAt.isAfter(clock.instant())) {
            session.status = SessionStatus.EXPIRED;
            session.updatedAt = clock.instant();
            store.update(session);
        }
        return session;
    }

    private Map<String, Object> summaryMap(ImportSession session) {
        Map<String, Object> map = new LinkedHashMap<>();
        map.put("sessionId", session.id.toString());
        map.put("fileName", session.sourceFileName);
        map.put("fileSha256", session.sourceSha256);
        map.put("summary", session.summary);
        return map;
    }

    private void audit(CurrentAdminUser actor, ImportSession session, String action, String summary, Map<String, Object> after) {
        try {
            audit.record(actor, session.storeId, action, summary, after);
        } catch (RuntimeException failure) {
            LOG.error("Audit entry for import session failed", failure);
        }
    }
}
