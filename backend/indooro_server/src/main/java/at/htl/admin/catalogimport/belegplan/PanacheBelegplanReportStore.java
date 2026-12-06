package at.htl.admin.catalogimport.belegplan;

import at.htl.service.PdfImportService.ParseReport;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.persistence.EntityManager;
import jakarta.transaction.Transactional;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;

/** PostgreSQL implementation of {@link BelegplanReportStore}. */
@ApplicationScoped
public class PanacheBelegplanReportStore implements BelegplanReportStore {

    @Inject
    EntityManager em;

    @Inject
    ObjectMapper mapper;

    @Override
    @Transactional
    public void save(Stored stored) {
        BelegplanReportEntity entity = new BelegplanReportEntity();
        entity.sessionId = stored.sessionId();
        entity.sourceSha256 = stored.sourceSha256();
        entity.pricesSha256 = stored.pricesSha256();
        entity.report = mapper.valueToTree(stored.report());
        entity.createdAt = Instant.now();
        em.persist(entity);
    }

    @Override
    @Transactional
    public Optional<Stored> find(UUID sessionId) {
        BelegplanReportEntity entity = em.find(BelegplanReportEntity.class, sessionId);
        if (entity == null) {
            return Optional.empty();
        }
        try {
            ParseReport report = mapper.treeToValue(entity.report, ParseReport.class);
            return Optional.of(new Stored(entity.sessionId, entity.sourceSha256, entity.pricesSha256, report));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Stored Belegplan report is unreadable", e);
        }
    }
}
