package at.htl.admin.repository;

import at.htl.admin.entity.OfferStatus;
import at.htl.admin.entity.StoreOfferEntity;
import at.htl.admin.service.OfferRules;
import jakarta.persistence.EntityManager;
import jakarta.persistence.LockModeType;
import jakarta.persistence.TypedQuery;
import org.junit.jupiter.api.Test;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** HQL is validated against a database only in CI; these tests pin clause shape, binding, lock and ordering. */
class StoreOfferRepositoryTest {

    @SuppressWarnings("unchecked")
    private static <T> TypedQuery<T> query() {
        TypedQuery<T> query = mock(TypedQuery.class);
        when(query.setParameter(anyString(), any())).thenReturn(query);
        when(query.setLockMode(any())).thenReturn(query);
        when(query.setFirstResult(anyInt())).thenReturn(query);
        when(query.setMaxResults(anyInt())).thenReturn(query);
        when(query.getResultList()).thenReturn(List.of());
        return query;
    }

    private static StoreOfferRepository repository(EntityManager em) {
        StoreOfferRepository repository = spy(new StoreOfferRepository());
        doReturn(em).when(repository).getEntityManager();
        return repository;
    }

    @Test
    void overlapIsInclusiveOnBothEndsIgnoresWithdrawnAndLocks() {
        EntityManager em = mock(EntityManager.class);
        TypedQuery<StoreOfferEntity> query = query();
        when(em.createQuery(anyString(), eq(StoreOfferEntity.class))).thenReturn(query);
        UUID store = UUID.randomUUID();
        LocalDate from = LocalDate.parse("2026-12-13");
        LocalDate to = LocalDate.parse("2026-12-20");

        repository(em).findOverlapping(store, 17, from, to, null);

        // Existing 12-07..12-13 and new 12-13..12-20 share the 13th: validFrom <= :to and validTo >= :from.
        verify(em).createQuery(argThat((String hql) -> hql.contains("o.validFrom <= :to and o.validTo >= :from")
                && hql.contains("o.status = :active") && !hql.contains("excludeId")), eq(StoreOfferEntity.class));
        verify(query).setParameter("active", OfferStatus.ACTIVE);
        verify(query).setParameter("from", from);
        verify(query).setParameter("to", to);
        verify(query).setLockMode(LockModeType.PESSIMISTIC_WRITE);
    }

    @Test
    void overlapExcludesTheOfferItself() {
        EntityManager em = mock(EntityManager.class);
        TypedQuery<StoreOfferEntity> query = query();
        when(em.createQuery(anyString(), eq(StoreOfferEntity.class))).thenReturn(query);
        UUID self = UUID.randomUUID();

        repository(em).findOverlapping(UUID.randomUUID(), 17, LocalDate.now(), LocalDate.now(), self);

        verify(em).createQuery(argThat((String hql) -> hql.contains("o.id <> :excludeId")), eq(StoreOfferEntity.class));
        verify(query).setParameter("excludeId", self);
    }

    @Test
    void listSortsByValidToThenIdAndPages() {
        EntityManager em = mock(EntityManager.class);
        TypedQuery<StoreOfferEntity> query = query();
        when(em.createQuery(anyString(), eq(StoreOfferEntity.class))).thenReturn(query);

        repository(em).list(UUID.randomUUID(), null, LocalDate.now(), 2, 50);

        verify(em).createQuery(argThat((String hql) -> hql.endsWith("order by o.validTo asc, o.id asc")
                && !hql.contains("status")), eq(StoreOfferEntity.class));
        verify(query).setFirstResult(100);
        verify(query).setMaxResults(50);
    }

    @Test
    void stateClausesCoverTheDerivedStates() {
        assertEquals("", StoreOfferRepository.stateClause(null));
        assertTrue(StoreOfferRepository.stateClause(OfferRules.State.VALID).contains("o.validFrom <= :today and o.validTo >= :today"));
        assertTrue(StoreOfferRepository.stateClause(OfferRules.State.UPCOMING).contains("o.validFrom > :today"));
        assertTrue(StoreOfferRepository.stateClause(OfferRules.State.EXPIRED).contains("o.validTo < :today"));
        assertTrue(StoreOfferRepository.stateClause(OfferRules.State.WITHDRAWN).contains(":withdrawn"));
        assertFalse(StoreOfferRepository.stateClause(OfferRules.State.WITHDRAWN).contains(":today"));
    }

    @Test
    void withdrawnFilterBindsOnlyItsOwnParameters() {
        EntityManager em = mock(EntityManager.class);
        TypedQuery<StoreOfferEntity> query = query();
        when(em.createQuery(anyString(), eq(StoreOfferEntity.class))).thenReturn(query);

        repository(em).list(UUID.randomUUID(), OfferRules.State.WITHDRAWN, LocalDate.now(), 0, 10);

        verify(query).setParameter("withdrawn", OfferStatus.WITHDRAWN);
    }
}
