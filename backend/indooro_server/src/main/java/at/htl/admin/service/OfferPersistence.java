package at.htl.admin.service;

import at.htl.admin.entity.StoreOfferEntity;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

/** Storage port of {@link StoreOfferService}; implemented by the repository, faked in unit tests. */
public interface OfferPersistence {

    /** Serialises offer writes of one store for the rest of the transaction (overlap check + write). */
    void lockStore(UUID storeId);

    StoreOfferEntity save(StoreOfferEntity offer);

    /** The offer only when it belongs to the store. */
    Optional<StoreOfferEntity> findInStore(UUID storeId, UUID offerId);

    /**
     * ACTIVE offers of the product whose period intersects {@code from..to} (inclusive), without {@code excludeId},
     * ordered by valid_from then id. Locks the rows for writing.
     */
    List<StoreOfferEntity> findOverlapping(UUID storeId, Integer productId, LocalDate from, LocalDate to, UUID excludeId);

    /** Page of offers filtered by state on {@code today}; null state = all. Sorted by valid_to, then id. */
    List<StoreOfferEntity> list(UUID storeId, OfferRules.State state, LocalDate today, int page, int size);

    long count(UUID storeId, OfferRules.State state, LocalDate today);

    /** All ACTIVE offers valid on {@code today}, sorted by valid_to, then id. */
    List<StoreOfferEntity> listValid(UUID storeId, LocalDate today);
}
