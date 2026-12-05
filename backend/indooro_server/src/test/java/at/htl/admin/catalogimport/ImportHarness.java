package at.htl.admin.catalogimport;

import at.htl.admin.service.AdminRole;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.StoreWriteLock;
import com.fasterxml.jackson.databind.JsonNode;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.Executor;

/** Wires the service against in-memory ports. */
class ImportHarness {

    static final CurrentAdminUser ACTOR = new CurrentAdminUser("sub", "tester", null, AdminRole.ADMIN, null);

    static class MutableClock extends Clock {
        Instant now = Instant.parse("2026-12-05T10:00:00Z");

        void advance(java.time.Duration d) {
            now = now.plus(d);
        }

        @Override
        public java.time.ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(java.time.ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return now;
        }
    }

    final ResolvedStore store = new ResolvedStore(UUID.fromString(CatalogImportFixtures.STORE_ID), CatalogImportFixtures.STORE_CODE);
    final InMemoryImportSessionStore sessions = new InMemoryImportSessionStore();
    final FakeCatalog catalog = new FakeCatalog(CatalogImportFixtures.catalog());
    final StoreWriteLock lock = new StoreWriteLock();
    final MutableClock clock = new MutableClock();
    final List<String> auditActions = new ArrayList<>();
    final List<Runnable> queued = new ArrayList<>();
    boolean auditFails;
    boolean queueWork;
    UUID layoutVersion = UUID.randomUUID();
    JsonNode layout = CatalogImportFixtures.layout();
    boolean hasLayout = true;
    final CatalogImportService service;

    ImportHarness() {
        ActiveLayoutPort layouts = storeId -> hasLayout ? Optional.of(new ActiveLayoutPort.ActiveLayout(layoutVersion, layout)) : Optional.empty();
        ImportAuditSink audit = (actor, storeId, action, summary, after) -> {
            if (auditFails) {
                throw new IllegalStateException("audit down");
            }
            auditActions.add(action);
        };
        Executor executor = task -> {
            if (queueWork) {
                queued.add(task);
            } else {
                task.run();
            }
        };
        service = new CatalogImportService(sessions, catalog, catalog, layouts, lock, audit, executor, clock);
    }

    CatalogImportService.Outcome create(List<IncomingRow> rows) {
        return create(rows, null);
    }

    CatalogImportService.Outcome create(List<IncomingRow> rows, String key) {
        return service.create(store, new CatalogImportService.CreateRequest("datei.csv", "abc", rows, null), key, ACTOR);
    }

    ApplyRequest confirm(ImportSession s, boolean remove) {
        return new ApplyRequest(remove, false, s.summary.changed(), s.summary.missing(), false);
    }

    ImportSession apply(ImportSession s, boolean remove) {
        return service.apply(store, s.id, confirm(s, remove), ACTOR).session();
    }

    ImportSession reload(ImportSession s) {
        return service.get(store.id(), s.id);
    }
}
