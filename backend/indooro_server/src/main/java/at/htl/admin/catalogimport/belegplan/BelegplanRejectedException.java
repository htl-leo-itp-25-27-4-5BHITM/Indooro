package at.htl.admin.catalogimport.belegplan;

import at.htl.admin.catalogimport.ImportException;
import at.htl.service.PdfImportService.ParseReport;

/** 422 for an unsupported PDF; {@code report} is attached to the error body when the parser got that far. */
public class BelegplanRejectedException extends ImportException {

    private final transient ParseReport report;

    public BelegplanRejectedException(String code, String text, ParseReport report) {
        super(422, code, text);
        this.report = report;
    }

    public ParseReport report() {
        return report;
    }
}
