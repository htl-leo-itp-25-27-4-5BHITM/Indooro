package at.htl.admin.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Table;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.UUID;

/** A time-limited offer of one product of one store. Never changes the product document. */
@Entity
@Table(name = "store_offers")
public class StoreOfferEntity extends AuditableEntity {

    @Column(name = "store_id", nullable = false)
    public UUID storeId;

    @Column(name = "product_id", nullable = false)
    public Integer productId;

    /** Canonical product key at write time (EP-21), null when the product had none. */
    @Column(name = "product_key", length = 40)
    public String productKey;

    @Column(nullable = false, length = 80)
    public String label;

    @Column(name = "offer_price", nullable = false, precision = 10, scale = 2)
    public BigDecimal offerPrice;

    /** Inclusive, store-local day. */
    @Column(name = "valid_from", nullable = false)
    public LocalDate validFrom;

    /** Inclusive, store-local day. */
    @Column(name = "valid_to", nullable = false)
    public LocalDate validTo;

    /** Second place; null = at the own shelf of the product. */
    @Column(name = "placement_layout_code", length = 40)
    public String placementLayoutCode;

    @Column(name = "route_stop", nullable = false)
    public boolean routeStop;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 12)
    public OfferStatus status = OfferStatus.ACTIVE;
}
