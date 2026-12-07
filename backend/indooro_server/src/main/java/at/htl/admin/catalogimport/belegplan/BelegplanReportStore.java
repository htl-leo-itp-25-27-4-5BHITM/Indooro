package at.htl.admin.catalogimport.belegplan;

import at.htl.service.PdfImportService.ParseReport;

import java.util.Optional;
import java.util.UUID;

/** Persistence port of the parse report of a Belegplan session (removed together with the session). */
public interface BelegplanReportStore {

    record Stored(UUID sessionId, String sourceSha256, String pricesSha256, ParseReport report) {
    }

    void save(Stored stored);

    Optional<Stored> find(UUID sessionId);
}
