package at.htl.admin.service;

import at.htl.service.LayoutService;
import io.quarkus.scheduler.Scheduled;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;

import java.time.Instant;
import java.util.function.LongSupplier;

/**
 * Taegliche Aufbewahrung: Upsell-Cache, Upsell-Events, Upsell-Dismissals, Katalog-Import-Sitzungen und Legacy-Layout-Versionen (Suchindex);
 * optional (Wert > 0) die Layout-Versionen je Filiale in der Datenbank.
 * Jeder Schritt laeuft isoliert; ein Fehler stoppt die uebrigen nicht.
 */
@ApplicationScoped
public class DataRetentionJob {

    private static final Logger LOG = Logger.getLogger(DataRetentionJob.class);

    @Inject
    DataRetentionService dataRetentionService;

    @Inject
    LayoutService layoutService;

    @Inject
    LayoutVersionRetention layoutVersionRetention;

    /** 0 = aus (Team-Entscheidung TD-21). */
    @ConfigProperty(name = "indooro.retention.layout-versions-per-store", defaultValue = "0")
    int layoutVersionsPerStore;

    @ConfigProperty(name = "indooro.retention.upsell-cache-days", defaultValue = "1")
    int upsellCacheDays;

    @ConfigProperty(name = "indooro.retention.upsell-events-days", defaultValue = "180")
    int upsellEventsDays;

    @ConfigProperty(name = "indooro.retention.upsell-dismissals-days", defaultValue = "30")
    int upsellDismissalsDays;

    @ConfigProperty(name = "indooro.retention.legacy-layout-versions", defaultValue = "50")
    int legacyLayoutVersions;

    @ConfigProperty(name = "indooro.retention.catalog-import-days", defaultValue = "30")
    int catalogImportDays;

    @ConfigProperty(name = "indooro.retention.audit-actor-days", defaultValue = "0")
    int auditActorDays;

    @ConfigProperty(name = "indooro.retention.disabled-access-days", defaultValue = "0")
    int disabledAccessDays;

    @Inject
    RetentionRunLog runLog = new RetentionRunLog(); // Initialwert nur fuer Unit-Tests ohne CDI

    @Scheduled(cron = "0 15 3 * * ?", concurrentExecution = Scheduled.ConcurrentExecution.SKIP)
    void purge() {
        Instant now = Instant.now();
        runStep("upsell-cache", () -> dataRetentionService.purgeUpsellCache(now, upsellCacheDays));
        runStep("upsell-events", () -> dataRetentionService.purgeUpsellEvents(now, upsellEventsDays));
        runStep("upsell-dismissals", () -> dataRetentionService.purgeUpsellDismissals(now, upsellDismissalsDays));
        runStep("catalog-import-sessions", () -> dataRetentionService.purgeCatalogImports(now, catalogImportDays));
        runStep("legacy-layout-versions", () -> layoutService.pruneLegacyVersions(legacyLayoutVersions));
        // Opt-in-Schritte: 0 = aus
        if (layoutVersionsPerStore > 0) {
            runStep("layout-versions", () -> layoutVersionRetention.purgeAll(layoutVersionsPerStore));
        }
        if (auditActorDays > 0) {
            runStep("audit-actors", () -> dataRetentionService.anonymiseAuditActors(now, auditActorDays));
        }
        if (disabledAccessDays > 0) {
            runStep("disabled-access", () -> dataRetentionService.anonymiseDisabledAccess(now, disabledAccessDays));
        }
    }

    private void runStep(String id, LongSupplier step) {
        try {
            long changed = step.getAsLong();
            if (changed > 0) {
                LOG.infof("Data retention changed %d rows in step %s", changed, id);
            }
            runLog.record(id, Instant.now(), changed, true);
        } catch (RuntimeException failure) {
            LOG.warnf(failure, "Data retention step failed: %s", id);
            runLog.record(id, Instant.now(), 0, false);
        }
    }
}
