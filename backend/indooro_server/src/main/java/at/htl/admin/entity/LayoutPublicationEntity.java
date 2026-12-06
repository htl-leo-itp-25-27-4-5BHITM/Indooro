package at.htl.admin.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

import java.time.Instant;
import java.util.UUID;

/** One append-only record per activation that changed the ACTIVE layout version of a store. */
@Entity
@Table(name = "layout_publications")
public class LayoutPublicationEntity extends AuditableEntity {

    public static final String KIND_PUBLISH = "PUBLISH";
    public static final String KIND_ROLLBACK = "ROLLBACK";

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "store_id", nullable = false)
    public StoreEntity store;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "layout_id", nullable = false)
    public LayoutVersionEntity layout;

    @Column(name = "version_no", nullable = false)
    public int versionNo;

    @Column(name = "previous_layout_id")
    public UUID previousLayoutId;

    @Column(name = "previous_version_no")
    public Integer previousVersionNo;

    @Column(nullable = false, length = 20)
    public String kind;

    @Column(columnDefinition = "TEXT")
    public String note;

    @Column(name = "published_by_role", length = 40)
    public String publishedByRole;

    @Column(name = "published_by_label", length = 120)
    public String publishedByLabel;

    @Column(name = "published_at", nullable = false)
    public Instant publishedAt;
}
