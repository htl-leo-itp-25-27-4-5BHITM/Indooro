package at.htl.admin.catalogimport.persistence;

import com.fasterxml.jackson.databind.JsonNode;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.IdClass;
import jakarta.persistence.Table;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.util.UUID;

@Entity
@Table(name = "catalog_import_rows")
@IdClass(ImportRowId.class)
public class ImportRowEntity {
    @Id
    @Column(name = "session_id")
    public UUID sessionId;
    @Id
    @Column(name = "row_no")
    public int rowNo;
    @Column(name = "source_line", nullable = false)
    public int sourceLine;
    @Column(name = "product_id")
    public Integer productId;
    @Column(nullable = false, length = 12)
    public String action;
    @Column(name = "reason_code", length = 40)
    public String reasonCode;
    @Column(name = "reason_text", length = 500)
    public String reasonText;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(columnDefinition = "jsonb")
    public JsonNode payload;
    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "before", columnDefinition = "jsonb")
    public JsonNode before;
    @Column(name = "apply_status", nullable = false, length = 10)
    public String applyStatus;
    @Column(name = "apply_reason", length = 500)
    public String applyReason;
    @Column(name = "post_apply_document_hash", length = 64)
    public String postApplyDocumentHash;
}
