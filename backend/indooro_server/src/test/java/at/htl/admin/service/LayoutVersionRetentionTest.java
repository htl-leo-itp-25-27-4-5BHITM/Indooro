package at.htl.admin.service;

import jakarta.persistence.EntityManager;
import jakarta.persistence.Query;
import jakarta.ws.rs.WebApplicationException;
import jakarta.ws.rs.core.Response;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class LayoutVersionRetentionTest {

    private static final UUID STORE_A = UUID.fromString("a2000000-0000-4000-8000-0000000000a1");
    private static final UUID STORE_B = UUID.fromString("a2000000-0000-4000-8000-0000000000b1");

    private EntityManager em;
    private Query query;
    private LayoutVersionPurger purger;
    private LayoutVersionRetention retention;

    @BeforeEach
    void setUp() {
        em = mock(EntityManager.class);
        query = mock(Query.class);
        purger = mock(LayoutVersionPurger.class);
        when(em.createNativeQuery(anyString())).thenReturn(query);
        when(query.setParameter(anyString(), any())).thenReturn(query);
        retention = new LayoutVersionRetention();
        retention.em = em;
        retention.purger = purger;
    }

    @Test
    void purgesOnlyStoresReturnedByTheGroupByQueryAndSumsDeletedRows() {
        when(query.getResultList()).thenReturn(List.of(STORE_A, STORE_B));
        when(purger.purgeStore(STORE_A, 5)).thenReturn(7L);
        when(purger.purgeStore(STORE_B, 5)).thenReturn(2L);

        assertEquals(9L, retention.purgeAll(5));

        verify(query).setParameter("keep", 5L);
        verify(purger).purgeStore(STORE_A, 5);
        verify(purger).purgeStore(STORE_B, 5);
    }

    @Test
    void zeroOrNegativeKeepDeletesNothingAndRunsNoQuery() {
        assertEquals(0L, retention.purgeAll(0));
        assertEquals(0L, retention.purgeAll(-1));

        verify(em, never()).createNativeQuery(anyString());
        verify(purger, never()).purgeStore(any(UUID.class), anyInt());
    }

    @Test
    void emptyQueryResultReturnsZeroAndPurgesNothing() {
        when(query.getResultList()).thenReturn(List.of());

        assertEquals(0L, retention.purgeAll(5));

        verify(purger, never()).purgeStore(any(UUID.class), anyInt());
    }

    @Test
    void lockTimeoutOfOneStoreLetsOthersRunAndEndsWithFailureNamingSkippedCount() {
        when(query.getResultList()).thenReturn(List.of(STORE_A, STORE_B));
        when(purger.purgeStore(eq(STORE_A), anyInt()))
                .thenThrow(new WebApplicationException("locked", Response.Status.CONFLICT));
        when(purger.purgeStore(eq(STORE_B), anyInt())).thenReturn(4L);

        IllegalStateException failure = assertThrows(IllegalStateException.class, () -> retention.purgeAll(5));

        verify(purger).purgeStore(STORE_B, 5);
        assertTrue(failure.getMessage().contains("1"), failure.getMessage());
        assertTrue(failure.getMessage().contains("skipped"), failure.getMessage());
    }
}
