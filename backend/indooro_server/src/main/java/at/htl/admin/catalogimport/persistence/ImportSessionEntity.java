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
@Table(name = "catalog_import_sessions")
public class ImportSessionEntity {
    @Id
    public UUID id;
    @Column(name = "store_id", nullable = false)
    public UUID storeId;
    @Column(name = "store_code", nullable = false, length = 50)
    public String storeCode;
    @Column(nullable = false, length = 20)
    public String status;
    @Column(name = "source_file_name", length = 255)
    public String sourceFileName;
    @Column(name = "source_sha256", length = 64)
    public String sourceSha256;
    @Column(name = "rows_sha256", nullable = false, length = 64)
    public String rowsSha256;
    @Column(name = "idempotency_key", length = 100)
    public String idempotencyKey;
    @Column(name = "layout_version_id")
    public UUID layoutVersionId;
    @Column(name = "base_hash", nullable = false, length = 64)
    public String baseHash;
    @Column(name = "base_product_count", nullable = false)
    public int baseProductCount;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "jsonb")
    public JsonNode options;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "jsonb")
    public JsonNode summary;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "apply_request", columnDefinition = "jsonb")
    public JsonNode applyRequest;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "apply_result", columnDefinition = "jsonb")
    public JsonNode applyResult;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "rollback_result", columnDefinition = "jsonb")
    public JsonNode rollbackResult;
    @Column(name = "created_by_role", length = 40)
    public String createdByRole;
    @Column(name = "created_by_label", length = 120)
    public String createdByLabel;
    @Column(name = "created_at", nullable = false)
    public Instant createdAt;
    @Column(name = "updated_at", nullable = false)
    public Instant updatedAt;
    @Column(name = "applied_at")
    public Instant appliedAt;
    @Column(name = "rolled_back_at")
    public Instant rolledBackAt;
    @Column(name = "expires_at", nullable = false)
    public Instant expiresAt;
}
