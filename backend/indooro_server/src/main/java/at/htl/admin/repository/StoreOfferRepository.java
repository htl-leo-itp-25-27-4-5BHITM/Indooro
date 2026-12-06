package at.htl.admin.repository;

import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.admin.service.OfferPersistence;
import at.htl.admin.service.OfferRules;
import io.quarkus.hibernate.orm.panache.PanacheRepositoryBase;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.persistence.LockModeType;
import jakarta.persistence.TypedQuery;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@ApplicationScoped
public class StoreOfferRepository implements PanacheRepositoryBase<StoreOfferEntity, UUID>, OfferPersistence {

    static final String ORDER = " order by o.validTo asc, o.id asc";

    /** Where clause (after "o.storeId = :storeId") per state; each state names the parameters it needs. */
    static String stateClause(OfferRules.State state) {
        if (state == null) {
            return "";
        }
        return switch (state) {
            case VALID -> " and o.status = :active and o.validFrom <= :today and o.validTo >= :today";
            case UPCOMING -> " and o.status = :active and o.validFrom > :today";
            case EXPIRED -> " and o.status = :active and o.validTo < :today";
            case WITHDRAWN -> " and o.status = :withdrawn";
        };
    }

    @Override
    public void lockStore(UUID storeId) {
        getEntityManager().find(StoreEntity.class, storeId, LockModeType.PESSIMISTIC_WRITE);
    }

    @Override
    public StoreOfferEntity save(StoreOfferEntity offer) {
        persist(offer);
        return offer;
    }

    @Override
    public Optional<StoreOfferEntity> findInStore(UUID storeId, UUID offerId) {
        return find("id = ?1 and storeId = ?2", offerId, storeId).firstResultOptional();
    }

    @Override
    public List<StoreOfferEntity> findOverlapping(UUID storeId, Integer productId, LocalDate from, LocalDate to,
                                                  UUID excludeId) {
        String hql = "from StoreOfferEntity o where o.storeId = :storeId and o.productId = :productId"
                + " and o.status = :active and o.validFrom <= :to and o.validTo >= :from"
                + (excludeId == null ? "" : " and o.id <> :excludeId")
                + " order by o.validFrom asc, o.id asc";
        TypedQuery<StoreOfferEntity> query = getEntityManager().createQuery(hql, StoreOfferEntity.class)
                .setParameter("storeId", storeId)
                .setParameter("productId", productId)
                .setParameter("active", OfferStatus.ACTIVE)
                .setParameter("from", from)
                .setParameter("to", to)
                .setLockMode(LockModeType.PESSIMISTIC_WRITE);
        if (excludeId != null) {
            query.setParameter("excludeId", excludeId);
        }
        return query.getResultList();
    }

    @Override
    public List<StoreOfferEntity> list(UUID storeId, OfferRules.State state, LocalDate today, int page, int size) {
        return bind(getEntityManager().createQuery("from StoreOfferEntity o where o.storeId = :storeId"
                + stateClause(state) + ORDER, StoreOfferEntity.class), storeId, state, today)
                .setFirstResult(page * size)
                .setMaxResults(size)
                .getResultList();
    }

    @Override
    public long count(UUID storeId, OfferRules.State state, LocalDate today) {
        return bind(getEntityManager().createQuery("select count(o) from StoreOfferEntity o where o.storeId = :storeId"
                + stateClause(state), Long.class), storeId, state, today).getSingleResult();
    }

    @Override
    public List<StoreOfferEntity> listValid(UUID storeId, LocalDate today) {
        return list(storeId, OfferRules.State.VALID, today, 0, Integer.MAX_VALUE);
    }

    private static <T> TypedQuery<T> bind(TypedQuery<T> query, UUID storeId, OfferRules.State state, LocalDate today) {
        query.setParameter("storeId", storeId);
        if (state == null) {
            return query;
        }
        if (state == OfferRules.State.WITHDRAWN) {
            return query.setParameter("withdrawn", OfferStatus.WITHDRAWN);
        }
        return query.setParameter("active", OfferStatus.ACTIVE).setParameter("today", today);
    }
}
