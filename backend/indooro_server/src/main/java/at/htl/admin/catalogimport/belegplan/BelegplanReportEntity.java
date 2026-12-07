package at.htl.admin.catalogimport.belegplan;

import com.fasterxml.jackson.databind.JsonNode;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "belegplan_import_reports")
public class BelegplanReportEntity {
    @Id
    @Column(name = "session_id")
    public UUID sessionId;
    @Column(name = "source_sha256", length = 64)
    public String sourceSha256;
    @Column(name = "prices_sha256", length = 64)
    public String pricesSha256;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false, columnDefinition = "jsonb")
    public JsonNode report;
    @Column(name = "created_at", nullable = false)
    public Instant createdAt;
}
