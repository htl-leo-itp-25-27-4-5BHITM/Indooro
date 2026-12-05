package at.htl.admin.catalogimport.persistence;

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
@Table(name = "catalog_import_snapshots")
public class ImportSnapshotEntity {
    @Id
    @Column(name = "session_id")
    public UUID sessionId;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false, columnDefinition = "jsonb")
    public JsonNode products;
    @Column(name = "created_at", nullable = false)
    public Instant createdAt;
}
