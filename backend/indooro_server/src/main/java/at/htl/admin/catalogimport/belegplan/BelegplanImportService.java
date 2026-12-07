package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.CatalogImportService;
import at.htl.admin.catalogimport.CatalogReadPort;
import at.htl.admin.catalogimport.CatalogReadPort.CatalogTooLargeException;
import at.htl.admin.catalogimport.CatalogReadPort.CatalogUnavailableException;
import at.htl.admin.catalogimport.ImportAuditSink;
import at.htl.admin.catalogimport.ImportException;
import at.htl.admin.catalogimport.ImportOptions;
import at.htl.admin.catalogimport.ImportSession;
import at.htl.admin.service.CurrentAdminUser;
import at.htl.model.Product;
import at.htl.service.CatalogStoreResolver.ResolvedStore;
import at.htl.service.PdfBudgetExceededException;
import at.htl.service.PdfImportService;
import at.htl.service.PdfImportService.BelegplanParseResult;
import at.htl.service.PdfImportService.ParseReport;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;
import org.jboss.logging.Logger;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Belegplan PDF to catalogue import session (add-belegplan-pdf-catalog-import). Parses, maps the items to rows and hands
 * them to the session service of EP-15; nothing is written to the catalogue.
 */
@ApplicationScoped
public class BelegplanImportService {

    private static final Logger LOG = Logger.getLogger(BelegplanImportService.class);

    public static final String BLOCKED_REASON = "BELEGPLAN_UNPARSED_LINES";

    public record Result(ImportSession session, ParseReport report, boolean replay) {
    }

    private final CatalogImportService sessions;
    private final CatalogReadPort reader;
    private final PdfImportService parser;
    private final BelegplanReportStore reports;
    private final ImportAuditSink audit;

    @Inject
    public BelegplanImportService(CatalogImportService sessions, CatalogReadPort reader, PdfImportService parser,
                                  BelegplanReportStore reports, ImportAuditSink audit) {
        this.sessions = sessions;
        this.reader = reader;
        this.parser = parser;
        this.reports = reports;
        this.audit = audit;
    }

    public Result create(ResolvedStore target, String fileName, byte[] pdf, byte[] priceList, CurrentAdminUser actor) {
        if (pdf == null || pdf.length == 0) {
            throw new WebApplicationException("Keine Datei hochgeladen", Response.Status.BAD_REQUEST);
        }
        BelegplanParseResult parsed;
        try {
            parsed = parser.parseDetailed(pdf);
        } catch (PdfImportService.PdfUnreadableException unreadable) {
            throw ImportException.unprocessable("PDF_UNREADABLE", "Die Datei ist kein lesbares, unverschlüsseltes PDF.");
        } catch (PdfBudgetExceededException tooComplex) {
            LOG.warnf("PDF budget exceeded: %s", tooComplex.reason());
            throw ImportException.unprocessable("PDF_TOO_COMPLEX",
                    "Das PDF ist zu aufwendig zu verarbeiten (Zeit-, Text- oder Speichergrenze). Bitte ein kleineres oder einfacheres PDF verwenden.");
        }
        ParseReport report = parsed.report();
        if (report.textLines() == 0) {
            throw new BelegplanRejectedException("PDF_NO_TEXT_LAYER",
                    "Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt.", report);
        }
        if (report.itemLines() == 0) {
            throw new BelegplanRejectedException("BELEGPLAN_NO_ITEMS",
                    "Im PDF wurde keine Artikelzeile (B<Fach>-P<Position> Artikelnummer Name Layout-Code) gefunden. "
                            + "Ist es ein Belegplan im erwarteten Format?", report);
        }
        if (parsed.items().size() > CatalogImportService.MAX_ROWS) {
            throw new BelegplanRejectedException("TOO_MANY_ROWS",
                    "Maximal " + CatalogImportService.MAX_ROWS + " Artikel pro Import.", report);
        }

        PriceListParser.Result prices = PriceListParser.parse(priceList);
        report = report.withPriceListIssues(prices.issues());
        Map<Integer, Product> own = readOwnById(target);
        List<String> scope = report.headers().stream().map(h -> h.category() + "/" + h.meter()).distinct().toList();
        BelegplanRowMapper.Mapped mapped = BelegplanRowMapper.map(parsed.items(), prices.prices(), own, scope);

        boolean blocked = report.unparsedItemLines() > 0 || report.itemsOutsideHeader() > 0;
        ImportOptions options = new ImportOptions(false, false, mapped.missingScope(), blocked ? BLOCKED_REASON : null);
        String pdfHash = sha256(pdf);
        String pricesHash = priceList == null || priceList.length == 0 ? null : sha256(priceList);

        CatalogImportService.Outcome outcome = sessions.create(target,
                new CatalogImportService.CreateRequest(fileName, pdfHash, mapped.rows(), options, mapped.preRejections()),
                null, actor);
        ImportSession session = outcome.session();
        if (outcome.replay()) {
            ParseReport stored = reports.find(session.id).map(BelegplanReportStore.Stored::report).orElse(report);
            return new Result(session, stored, true);
        }
        reports.save(new BelegplanReportStore.Stored(session.id, pdfHash, pricesHash, report));
        audit(actor, session, report, pdfHash);
        return new Result(session, report, false);
    }

    private Map<Integer, Product> readOwnById(ResolvedStore target) {
        try {
            Map<Integer, Product> byId = new LinkedHashMap<>();
            for (Product product : reader.readOwnProducts(target)) {
                if (product.getId() != null) {
                    byId.put(product.getId(), product);
                }
            }
            return byId;
        } catch (CatalogTooLargeException tooLarge) {
            throw ImportException.unprocessable("CATALOG_TOO_LARGE",
                    "Der Markt hat mehr als " + CatalogReadPort.MAX_PRODUCTS + " Produkte; Import über Sitzungen ist nicht möglich.");
        } catch (CatalogUnavailableException unavailable) {
            throw ImportException.unavailable("CATALOG_UNAVAILABLE", "Der Produktkatalog ist nicht erreichbar.");
        }
    }

    /** Counts, hash and pages only: no product names, no prices. */
    private void audit(CurrentAdminUser actor, ImportSession session, ParseReport report, String pdfHash) {
        try {
            Map<String, Object> after = new LinkedHashMap<>();
            after.put("sessionId", session.id.toString());
            after.put("fileSha256", pdfHash);
            after.put("pages", report.pages());
            after.put("itemLines", report.itemLines());
            after.put("unparsedItemLines", report.unparsedItemLines());
            after.put("summary", session.summary);
            audit.record(actor, session.storeId, "IMPORT_SESSION_CREATE_BELEGPLAN", "Belegplan-Import-Sitzung angelegt", after);
        } catch (RuntimeException failure) {
            LOG.error("Audit entry for Belegplan session failed", failure);
        }
    }

    public ParseReport report(UUID sessionId) {
        return reports.find(sessionId).map(BelegplanReportStore.Stored::report).orElseThrow(() ->
                new ImportException(404, "BELEGPLAN_REPORT_NOT_FOUND", "Zu dieser Sitzung gibt es keinen Belegplan-Bericht."));
    }

    static String sha256(byte[] bytes) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(bytes);
            return java.util.HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
