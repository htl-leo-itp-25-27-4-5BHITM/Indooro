package at.htl.admin.service;

import jakarta.enterprise.context.ApplicationScoped;
import org.eclipse.microprofile.config.inject.ConfigProperty;

import java.util.ArrayList;
import java.util.List;

/**
 * Register aller automatischen Aufbewahrungsschritte. Die Werte stammen aus den bestehenden Konfigurationsschluesseln
 * (Namen und Standardwerte unveraendert); das Register validiert sie und ist die einzige Quelle fuer den Admin-Endpunkt
 * und den Inventar-Abdeckungstest.
 */
@ApplicationScoped
public class RetentionPolicy {

    /** Marker, der personenbezogene Felder bei der Anonymisierung ersetzt. */
    public static final String ANONYMISED = "anonymisiert";

    static final String P_ERROR_DAYS = "indooro.error-logs.retention-days";
    static final String P_ERROR_ROWS = "indooro.error-logs.max-rows";
    static final String P_UPSELL_CACHE = "indooro.retention.upsell-cache-days";
    static final String P_UPSELL_EVENTS = "indooro.retention.upsell-events-days";
    static final String P_UPSELL_DISMISSALS = "indooro.retention.upsell-dismissals-days";
    static final String P_CATALOG_IMPORT = "indooro.retention.catalog-import-days";
    static final String P_LEGACY_LAYOUTS = "indooro.retention.legacy-layout-versions";
    static final String P_LAYOUT_VERSIONS = "indooro.retention.layout-versions-per-store";
    static final String P_AUDIT_ACTOR = "indooro.retention.audit-actor-days";
    static final String P_DISABLED_ACCESS = "indooro.retention.disabled-access-days";

    @ConfigProperty(name = P_ERROR_DAYS, defaultValue = "30")
    int errorLogDays;

    @ConfigProperty(name = P_ERROR_ROWS, defaultValue = "50000")
    int errorLogMaxRows;

    @ConfigProperty(name = P_UPSELL_CACHE, defaultValue = "1")
    int upsellCacheDays;

    @ConfigProperty(name = P_UPSELL_EVENTS, defaultValue = "180")
    int upsellEventsDays;

    @ConfigProperty(name = P_UPSELL_DISMISSALS, defaultValue = "30")
    int upsellDismissalsDays;

    @ConfigProperty(name = P_CATALOG_IMPORT, defaultValue = "30")
    int catalogImportDays;

    @ConfigProperty(name = P_LEGACY_LAYOUTS, defaultValue = "50")
    int legacyLayoutVersions;

    @ConfigProperty(name = P_LAYOUT_VERSIONS, defaultValue = "0")
    int layoutVersionsPerStore;

    @ConfigProperty(name = P_AUDIT_ACTOR, defaultValue = "0")
    int auditActorDays;

    @ConfigProperty(name = P_DISABLED_ACCESS, defaultValue = "0")
    int disabledAccessDays;

    /** Fuer CDI. */
    public RetentionPolicy() {
    }

    /** Fuer Tests: alle Werte direkt setzen. */
    RetentionPolicy(int errorLogDays, int errorLogMaxRows, int upsellCacheDays, int upsellEventsDays,
                    int upsellDismissalsDays, int catalogImportDays, int legacyLayoutVersions, int layoutVersionsPerStore,
                    int auditActorDays,
                    int disabledAccessDays) {
        this.errorLogDays = errorLogDays;
        this.errorLogMaxRows = errorLogMaxRows;
        this.upsellCacheDays = upsellCacheDays;
        this.upsellEventsDays = upsellEventsDays;
        this.upsellDismissalsDays = upsellDismissalsDays;
        this.catalogImportDays = catalogImportDays;
        this.legacyLayoutVersions = legacyLayoutVersions;
        this.layoutVersionsPerStore = layoutVersionsPerStore;
        this.auditActorDays = auditActorDays;
        this.disabledAccessDays = disabledAccessDays;
    }

    /** Standardwerte, wie sie ohne Ueberschreibung gelten. */
    static RetentionPolicy defaults() {
        return new RetentionPolicy(30, 50_000, 1, 180, 30, 30, 50, 0, 0, 0);
    }

    /** Alle Schritte in fester Reihenfolge. */
    public List<RetentionStep> steps() {
        List<RetentionStep> steps = new ArrayList<>();
        steps.add(new RetentionStep("error-logs",
                "Fehlerprotokoll (Tage; zusaetzlich max. " + errorLogMaxRows + " Zeilen)", "error_logs",
                RetentionKind.DAYS, errorLogDays, P_ERROR_DAYS, true));
        steps.add(new RetentionStep("upsell-cache", "Upsell-Cache", "upsell_suggestion_cache",
                RetentionKind.DAYS, upsellCacheDays, P_UPSELL_CACHE, true));
        steps.add(new RetentionStep("upsell-events", "Upsell-Ereignisse", "upsell_events",
                RetentionKind.DAYS, upsellEventsDays, P_UPSELL_EVENTS, true));
        steps.add(new RetentionStep("upsell-dismissals", "Upsell-Ablehnungen", "upsell_dismissals",
                RetentionKind.DAYS, upsellDismissalsDays, P_UPSELL_DISMISSALS, true));
        steps.add(new RetentionStep("catalog-import-sessions", "Katalog-Import-Sitzungen", "catalog_import_sessions",
                RetentionKind.DAYS, catalogImportDays, P_CATALOG_IMPORT, true));
        steps.add(new RetentionStep("legacy-layout-versions", "Alte Layout-Versionen (Legacy)", "Layout-Index (OpenSearch)",
                RetentionKind.COUNT, legacyLayoutVersions, P_LEGACY_LAYOUTS, true));
        steps.add(new RetentionStep("layout-versions", "Layout-Versionen je Filiale", "layout_versions",
                RetentionKind.COUNT, layoutVersionsPerStore, P_LAYOUT_VERSIONS, layoutVersionsPerStore > 0));
        steps.add(new RetentionStep("audit-actors", "Anonymisierung der Akteure im Audit-Protokoll", "audit_logs",
                RetentionKind.DAYS, auditActorDays, P_AUDIT_ACTOR, auditActorDays > 0));
        steps.add(new RetentionStep("disabled-access", "Anonymisierung deaktivierter Zugaenge", "user_access_assignments",
                RetentionKind.DAYS, disabledAccessDays, P_DISABLED_ACCESS, disabledAccessDays > 0));
        return List.copyOf(steps);
    }

    /** Alle Konfigurationsschluessel, auch der zweite des Fehlerprotokolls (Zeilenobergrenze). */
    public List<String> properties() {
        List<String> properties = new ArrayList<>();
        for (RetentionStep step : steps()) {
            properties.add(step.property());
        }
        properties.add(P_ERROR_ROWS);
        return List.copyOf(properties);
    }

    /** Wirft {@link IllegalStateException}, wenn ein Wert ausserhalb des erlaubten Bereichs liegt. */
    public void validate() {
        require(P_ERROR_DAYS, errorLogDays, 1);
        require(P_ERROR_ROWS, errorLogMaxRows, 1);
        require(P_UPSELL_CACHE, upsellCacheDays, 1);
        require(P_UPSELL_EVENTS, upsellEventsDays, 1);
        require(P_UPSELL_DISMISSALS, upsellDismissalsDays, 1);
        require(P_CATALOG_IMPORT, catalogImportDays, 1);
        require(P_LEGACY_LAYOUTS, legacyLayoutVersions, 1);
        require(P_LAYOUT_VERSIONS, layoutVersionsPerStore, 0);
        require(P_AUDIT_ACTOR, auditActorDays, 0);
        require(P_DISABLED_ACCESS, disabledAccessDays, 0);
    }

    private static void require(String property, int value, int min) {
        if (value < min) {
            throw new IllegalStateException(
                    "Ungueltiger Wert fuer " + property + ": " + value + " (erlaubt: >= " + min + ")");
        }
    }
}
