package at.htl.admin.catalogimport;

import at.htl.model.Product;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static at.htl.admin.catalogimport.CatalogImportFixtures.row;
import static at.htl.admin.catalogimport.CatalogImportFixtures.rows;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CatalogImportApplyTest {

    private static ImportException error(Runnable call) {
        return assertThrows(ImportException.class, call::run);
    }

    private static List<IncomingRow> manyNew(int count) {
        List<IncomingRow> rows = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            rows.add(row(i + 2, null, "Neu " + i, 1.0, "520/1/" + (i % 99 + 1) + "/" + (i / 99 % 99 + 1)));
        }
        return rows;
    }

    // ------------------------------------------------------------ create

    @Test
    void createComputesTheSummaryAndWritesNothing() {
        ImportHarness h = new ImportHarness();
        String before = h.catalog.hash();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        assertEquals(SessionStatus.OPEN, s.status);
        assertEquals(2, s.summary.newCount());
        assertEquals(3, s.summary.changed());
        assertEquals(5, s.summary.missing());
        assertEquals(before, h.catalog.hash());
        assertEquals(0, h.catalog.upsertCalls + h.catalog.deleteCalls);
        assertTrue(h.auditActions.contains("IMPORT_SESSION_CREATE"));
        assertEquals(12, h.service.rows(h.store.id(), s.id, null, null, 0, 200).total());
        assertEquals(3, h.service.rows(h.store.id(), s.id, ImportAction.CHANGED, null, 0, 200).total());
        assertEquals(2, h.service.rows(h.store.id(), s.id, ImportAction.CHANGED, null, 0, 2).rows().size());
    }

    @Test
    void storeWithoutActiveLayoutIsRefusedAndNoSessionExists() {
        ImportHarness h = new ImportHarness();
        h.hasLayout = false;
        ImportException e = error(() -> h.create(rows("rows-updated.json")));
        assertEquals(409, e.getResponse().getStatus());
        assertEquals("NO_ACTIVE_LAYOUT", e.code());
        assertTrue(h.service.list(h.store.id()).isEmpty());
    }

    @Test
    void tooManyRowsAreRefusedAndNothingIsStored() {
        ImportHarness h = new ImportHarness();
        ImportException e = error(() -> h.create(manyNew(10_001)));
        assertEquals(400, e.getResponse().getStatus());
        assertTrue(h.service.list(h.store.id()).isEmpty());
        h.create(manyNew(10_000)); // the limit itself is fine
    }

    @Test
    void catalogueAboveTenThousandProductsIsTooLarge() {
        ImportHarness h = new ImportHarness();
        for (int i = 1000; i < 11_001; i++) {
            h.catalog.products.put(i, new Product(i, "P" + i, 1.0, "520/1/1/1", CatalogImportFixtures.STORE_ID, CatalogImportFixtures.STORE_CODE));
        }
        ImportException e = error(() -> h.create(rows("rows-updated.json")));
        assertEquals(422, e.getResponse().getStatus());
        assertEquals("CATALOG_TOO_LARGE", e.code());
    }

    @Test
    void sameKeyAndRowsReplayDifferentRowsConflict() {
        ImportHarness h = new ImportHarness();
        ImportSession first = h.create(rows("rows-updated.json"), "key-1").session();
        CatalogImportService.Outcome again = h.create(rows("rows-updated.json"), "key-1");
        assertTrue(again.replay());
        assertEquals(first.id, again.session().id);
        assertEquals(1, h.service.list(h.store.id()).size());
        assertEquals("IDEMPOTENCY_KEY_REUSED", error(() -> h.create(rows("rows-unchanged.json"), "key-1")).code());
    }

    @Test
    void identicalRowsWhileOpenReturnTheOpenSession() {
        ImportHarness h = new ImportHarness();
        ImportSession first = h.create(rows("rows-updated.json")).session();
        CatalogImportService.Outcome again = h.create(rows("rows-updated.json"));
        assertTrue(again.replay());
        assertEquals(first.id, again.session().id);
    }

    @Test
    void atMostThreeSessionsStayOpenTheOldestIsDiscarded() {
        ImportHarness h = new ImportHarness();
        List<ImportSession> created = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            h.clock.advance(Duration.ofMinutes(1));
            created.add(h.create(manyNew(i + 1)).session());
        }
        assertEquals(SessionStatus.DISCARDED, h.reload(created.get(0)).status);
        assertEquals(SessionStatus.OPEN, h.reload(created.get(1)).status);
        assertEquals(SessionStatus.OPEN, h.reload(created.get(3)).status);
    }

    @Test
    void openSessionExpiresAfter24Hours() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.clock.advance(Duration.ofHours(25));
        assertEquals(SessionStatus.EXPIRED, h.reload(s).status);
        assertEquals("SESSION_EXPIRED", error(() -> h.apply(s, false)).code());
    }

    @Test
    void discardOnlyForOpenSessions() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.service.discard(h.store.id(), s.id, ImportHarness.ACTOR);
        assertEquals(SessionStatus.DISCARDED, h.reload(s).status);
        assertEquals("SESSION_NOT_OPEN", error(() -> h.service.discard(h.store.id(), s.id, ImportHarness.ACTOR)).code());
    }

    // ------------------------------------------------------------ apply

    @Test
    void applyWithRemovalLeavesTheExpectedCatalogue() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        ImportSession done = h.apply(s, true);
        assertEquals(SessionStatus.APPLIED, h.reload(done).status);
        assertEquals(7, h.catalog.products.size());
        assertEquals(0.99, h.catalog.products.get(103).getPrice());
        assertTrue(h.catalog.products.containsKey(201) && h.catalog.products.containsKey(202));
        for (int id = 106; id <= 110; id++) {
            assertFalse(h.catalog.products.containsKey(id));
        }
        ApplyResult result = h.reload(s).applyResult;
        assertEquals(2, result.created());
        assertEquals(3, result.updated());
        assertEquals(5, result.removed());
        assertTrue(result.complete());
        assertNotNull(h.sessions.snapshot(s.id).orElse(null));
        assertEquals(10, h.sessions.snapshot(s.id).orElseThrow().size());
        assertFalse(h.lock.isLocked(h.store.id()));
    }

    @Test
    void applyWithoutRemovalKeepsMissingProducts() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, false);
        assertEquals(12, h.catalog.products.size());
    }

    @Test
    void wrongConfirmationIsRefusedAndNothingIsWritten() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        String before = h.catalog.hash();
        ImportException e = error(() -> h.service.apply(h.store, s.id, new ApplyRequest(true, false, 3, 4, false), ImportHarness.ACTOR));
        assertEquals(409, e.getResponse().getStatus());
        e = error(() -> h.service.apply(h.store, s.id, new ApplyRequest(true, false, 2, 5, false), ImportHarness.ACTOR));
        assertEquals("CONFIRMATION_MISMATCH", e.code());
        assertEquals(before, h.catalog.hash());
        assertEquals(SessionStatus.OPEN, h.reload(s).status);
        assertFalse(h.lock.isLocked(h.store.id()));
    }

    @Test
    void rejectedRowsBlockApplyUntilSkippedExplicitly() {
        ImportHarness h = new ImportHarness();
        List<IncomingRow> rows = new ArrayList<>(rows("rows-unchanged.json"));
        rows.add(row(12, "999", "Ohne Regal", 1.0, "999/1/1/1"));
        ImportSession s = h.create(rows).session();
        assertEquals(1, s.summary.rejected());
        assertEquals("REJECTED_ROWS_PRESENT", error(() -> h.apply(s, false)).code());
        ImportSession done = h.service.apply(h.store, s.id, new ApplyRequest(false, true, 0, 0, false), ImportHarness.ACTOR).session();
        assertEquals(SessionStatus.APPLIED, h.reload(done).status);
        assertFalse(h.catalog.products.containsKey(999));
    }

    @Test
    void massRemovalNeedsItsOwnConfirmation() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, "101", "Vollmilch 1L", 1.19, "520/1/1/1"))).session();
        assertEquals(9, s.summary.missing());
        ImportException e = error(() -> h.service.apply(h.store, s.id, new ApplyRequest(true, false, 0, 9, false), ImportHarness.ACTOR));
        assertEquals("MASS_REMOVAL_UNCONFIRMED", e.code());
        h.service.apply(h.store, s.id, new ApplyRequest(true, false, 0, 9, true), ImportHarness.ACTOR);
        assertEquals(1, h.catalog.products.size());
    }

    @Test
    void catalogueChangedMeanwhileMarksTheSessionStale() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.catalog.products.remove(110);
        ImportException e = error(() -> h.apply(s, true));
        assertEquals("SESSION_STALE", e.code());
        assertEquals(409, e.getResponse().getStatus());
        assertEquals(SessionStatus.STALE, h.reload(s).status);
        assertEquals(9, h.catalog.products.size());
        assertFalse(h.lock.isLocked(h.store.id()));
    }

    @Test
    void layoutChangedMeanwhileMarksTheSessionStale() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.layoutVersion = java.util.UUID.randomUUID();
        assertEquals("SESSION_STALE", error(() -> h.apply(s, true)).code());
        assertEquals(SessionStatus.STALE, h.reload(s).status);
    }

    @Test
    void applyingAnAppliedSessionReplaysWithoutWriting() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, true);
        int calls = h.catalog.upsertCalls + h.catalog.deleteCalls;
        CatalogImportService.Outcome again = h.service.apply(h.store, s.id, h.confirm(s, true), ImportHarness.ACTOR);
        assertTrue(again.replay());
        assertEquals(SessionStatus.APPLIED, again.session().status);
        assertNotNull(again.session().applyResult);
        assertEquals(calls, h.catalog.upsertCalls + h.catalog.deleteCalls);
    }

    @Test
    void interruptedApplyResumesWithOnlyTheRemainingRows() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(manyNew(1500)).session();
        h.catalog.failAfterDocuments = 1000;
        h.apply(s, false);
        ImportSession partial = h.reload(s);
        assertEquals(SessionStatus.APPLY_PARTIAL, partial.status);
        assertEquals(1010, h.catalog.products.size());
        assertEquals(500, h.service.progress(partial).get("unknown"));
        assertFalse(h.lock.isLocked(h.store.id()));

        h.catalog.failAfterDocuments = -1;
        int writtenBefore = h.catalog.documentsWritten;
        h.apply(partial, false);
        assertEquals(500, h.catalog.documentsWritten - writtenBefore);
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
        assertEquals(1510, h.catalog.products.size());
    }

    @Test
    void writeThatCommittedBeforeTimingOutIsVerifiedNotRewritten() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, null, "Neu", 1.0, "520/1/3/1"))
                .stream().toList()).session();
        h.catalog.commitThenUnknown = 1;
        h.apply(s, false);
        assertEquals(SessionStatus.APPLY_PARTIAL, h.reload(s).status);
        assertEquals(1, h.catalog.upsertCalls);
        h.apply(h.reload(s), false);
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
        assertEquals(1, h.catalog.upsertCalls, "verified by read, not rewritten");
        ImportRow row = h.sessions.rowsAfter(s.id, java.util.Set.of(ImportAction.NEW), java.util.Set.of(ApplyStatus.SAVED), 0, 10).get(0);
        assertNotNull(row.postApplyHash);
    }

    @Test
    void writeThatDidNotCommitIsRetriedOnResume() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, null, "Neu", 1.0, "520/1/3/1"))).session();
        h.catalog.dropThenUnknown = 1;
        h.apply(s, false);
        assertEquals(SessionStatus.APPLY_PARTIAL, h.reload(s).status);
        h.apply(h.reload(s), false);
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
        assertEquals(2, h.catalog.upsertCalls);
    }

    @Test
    void inconclusiveVerificationLeavesTheRowUnknown() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(List.of(row(2, null, "Neu", 1.0, "520/1/3/1"))).session();
        h.catalog.commitThenUnknown = 1;
        h.apply(s, false);
        h.catalog.readsFail = true;
        h.apply(h.reload(s), false);
        ImportSession after = h.reload(s);
        assertEquals(SessionStatus.APPLY_PARTIAL, after.status);
        assertEquals(1, h.service.progress(after).get("unknown"));
    }

    @Test
    void editMadeDuringAPauseIsPreservedAsConflict() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.catalog.failAfterDocuments = 0;
        h.apply(s, false);
        assertEquals(SessionStatus.APPLY_PARTIAL, h.reload(s).status);
        h.catalog.products.get(103).setPrice(5.55); // manual edit of a product the session wants to change
        h.catalog.failAfterDocuments = -1;
        h.apply(h.reload(s), false);
        ImportSession after = h.reload(s);
        assertEquals(SessionStatus.APPLY_PARTIAL, after.status);
        assertEquals(5.55, h.catalog.products.get(103).getPrice());
        assertEquals(1, after.applyResult.failed());
        assertEquals(0.65, h.catalog.products.get(104).getPrice());
    }

    @Test
    void staleHeartbeatMakesAnApplyingSessionResumable() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.queueWork = true;
        h.service.apply(h.store, s.id, h.confirm(s, false), ImportHarness.ACTOR);
        assertEquals(SessionStatus.APPLYING, h.reload(s).status);
        // fresh heartbeat: a repeated apply is accepted as the same running apply
        assertTrue(h.service.apply(h.store, s.id, h.confirm(s, false), ImportHarness.ACTOR).replay());
        // the worker died: its lock is gone with the process
        h.lock.releaseExclusive(h.store.id(), s.id);
        h.queued.clear();
        h.clock.advance(Duration.ofMinutes(11));
        h.queueWork = false;
        h.service.apply(h.store, s.id, h.confirm(s, false), ImportHarness.ACTOR);
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
    }

    // ------------------------------------------------------------ writers and audit

    @Test
    void ordinaryWritersGet409WhileTheSessionHoldsTheLock() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.queueWork = true;
        h.service.apply(h.store, s.id, h.confirm(s, false), ImportHarness.ACTOR);
        jakarta.ws.rs.WebApplicationException e = assertThrows(jakarta.ws.rs.WebApplicationException.class,
                () -> h.lock.acquireWriter(h.store.id()));
        assertEquals(409, e.getResponse().getStatus());
        h.queued.forEach(Runnable::run);
        try (var ticket = h.lock.acquireWriter(h.store.id())) {
            assertNotNull(ticket);
        }
    }

    @Test
    void ordinaryWriterInFlightDelaysTheSessionLockThenSucceeds() throws Exception {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        var ticket = h.lock.acquireWriter(h.store.id());
        Thread releaser = new Thread(() -> {
            try {
                Thread.sleep(200);
            } catch (InterruptedException ignored) {
            }
            ticket.close();
        });
        releaser.start();
        h.apply(s, false);
        releaser.join();
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
    }

    @Test
    void auditFailureDoesNotChangeTheOutcome() {
        ImportHarness h = new ImportHarness();
        h.auditFails = true;
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, true);
        assertEquals(SessionStatus.APPLIED, h.reload(s).status);
        assertEquals(7, h.catalog.products.size());
    }

    @Test
    void everyStepIsAudited() {
        ImportHarness h = new ImportHarness();
        ImportSession s = h.create(rows("rows-updated.json")).session();
        h.apply(s, true);
        h.service.rollback(h.store, s.id, ImportHarness.ACTOR);
        assertTrue(h.auditActions.containsAll(List.of("IMPORT_SESSION_CREATE", "IMPORT_SESSION_APPLY",
                "IMPORT_SESSION_APPLY_DONE", "IMPORT_SESSION_ROLLBACK")));
        ImportSession d = h.create(manyNew(2)).session();
        h.service.discard(h.store.id(), d.id, ImportHarness.ACTOR);
        assertTrue(h.auditActions.contains("IMPORT_SESSION_DISCARD"));
        assertNull(h.reload(d).applyResult);
        assertSame(SessionStatus.DISCARDED, h.reload(d).status);
    }

    @Test
    void parallelCreateWithTheSameKeyAnswersWithTheWinnersSession() {
        ImportHarness h = new ImportHarness();
        List<IncomingRow> rows = rows("rows-updated.json");
        ImportSession winner = h.create(rows, "same-key").session();
        // the unique index rejects the second insert although the pre-check did not see the first session yet
        InMemoryImportSessionStore racing = new InMemoryImportSessionStore() {
            private boolean first = true;
            @Override
            public synchronized Optional<ImportSession> findByIdempotencyKey(UUID storeId, String key) {
                if (first) {
                    first = false;
                    return Optional.empty();
                }
                return h.sessions.findByIdempotencyKey(storeId, key);
            }

            @Override
            public synchronized void create(ImportSession session, List<ImportRow> newRows) {
                throw new IllegalStateException("duplicate key value violates unique constraint");
            }
        };
        CatalogImportService service = new CatalogImportService(racing, h.catalog, h.catalog, storeId -> Optional.of(
                new ActiveLayoutPort.ActiveLayout(h.layoutVersion, h.layout)), h.lock, (a, s, act, sum, after) -> { },
                Runnable::run, java.time.Clock.systemUTC());
        CatalogImportService.Outcome outcome = service.create(h.store,
                new CatalogImportService.CreateRequest("datei.csv", "abc", rows, null), "same-key", ImportHarness.ACTOR);
        assertTrue(outcome.replay());
        assertEquals(winner.id, outcome.session().id);
    }

    @Test
    void blockedRemovalReasonRefusesApplyWithRemovalOnly() {
        ImportHarness h = new ImportHarness();
        ImportOptions options = new ImportOptions(false, false, null, "BELEGPLAN_UNPARSED_LINES");
        ImportSession session = h.service.create(h.store, new CatalogImportService.CreateRequest("b.pdf", "abc",
                List.of(row(2, "101", "Vollmilch 1L", 1.19, "520/1/1/1")), options), null, ImportHarness.ACTOR).session();

        ImportException blocked = error(() -> h.apply(session, true));
        assertEquals(409, blocked.getResponse().getStatus());
        assertEquals("BELEGPLAN_UNPARSED_LINES", blocked.code());

        assertEquals(SessionStatus.APPLIED, h.reload(h.apply(session, false)).status);
    }
}
