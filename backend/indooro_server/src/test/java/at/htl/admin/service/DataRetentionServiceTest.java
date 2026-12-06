package at.htl.admin.service;

import at.htl.admin.entity.UserAccessStatus;
import jakarta.persistence.EntityManager;
import jakarta.persistence.Query;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class DataRetentionServiceTest {

    private static final Instant NOW = Instant.parse("2026-10-18T03:15:00Z");

    private DataRetentionService service;
    private EntityManager entityManager;
    private Query query;

    @BeforeEach
    void setUp() {
        entityManager = mock(EntityManager.class);
        query = mock(Query.class);
        service = new DataRetentionService();
        service.entityManager = entityManager;

        when(entityManager.createQuery(anyString())).thenReturn(query);
        when(query.setParameter(anyString(), any())).thenReturn(query);
        when(query.executeUpdate()).thenReturn(7);
        when(entityManager.createNativeQuery(anyString())).thenReturn(query);
    }

    @Test
    void upsellCachePurgeTargetsExpiresAtWithOneDayCutoff() {
        long deleted = service.purgeUpsellCache(NOW, 1);

        assertEquals(7L, deleted);
        String hql = hql();
        assertTrue(hql.contains("UpsellSuggestionCacheEntity"), hql);
        assertTrue(hql.contains("expiresAt < :cutoff"), hql);
        verify(query).setParameter("cutoff", Instant.parse("2026-10-17T03:15:00Z"));
    }

    @Test
    void upsellEventsPurgeTargetsCreatedAtWithRetentionCutoff() {
        long deleted = service.purgeUpsellEvents(NOW, 180);

        assertEquals(7L, deleted);
        String hql = hql();
        assertTrue(hql.contains("UpsellEventEntity"), hql);
        assertTrue(hql.contains("createdAt < :cutoff"), hql);
        verify(query).setParameter("cutoff", NOW.minusSeconds(180L * 86_400L));
    }

    @Test
    void upsellDismissalsPurgeTargetsSuppressedUntilAndKeepsNullRows() {
        long deleted = service.purgeUpsellDismissals(NOW, 30);

        assertEquals(7L, deleted);
        String hql = hql();
        assertTrue(hql.contains("UpsellDismissalEntity"), hql);
        // NULL suppressedUntil never satisfies "< :cutoff", so open-ended dismissals are kept.
        assertTrue(hql.contains("suppressedUntil < :cutoff"), hql);
        verify(query).setParameter("cutoff", NOW.minusSeconds(30L * 86_400L));
    }

    @Test
    void anonymiseAuditActorsIssuesTwoStatementsAndSumsCounts() {
        when(query.executeUpdate()).thenReturn(3, 2);

        long changed = service.anonymiseAuditActors(NOW, 365);

        assertEquals(5L, changed);
        // The append-only trigger of audit_logs only lets this transaction rewrite actor and content columns.
        ArgumentCaptor<String> guard = ArgumentCaptor.forClass(String.class);
        verify(entityManager).createNativeQuery(guard.capture());
        assertTrue(guard.getValue().contains("indooro.audit_anonymise"), guard.getValue());
        ArgumentCaptor<String> captor = ArgumentCaptor.forClass(String.class);
        verify(entityManager, times(2)).createQuery(captor.capture());
        String first = captor.getAllValues().get(0);
        String second = captor.getAllValues().get(1);
        assertTrue(first.contains("AuditLogEntity"), first);
        assertTrue(first.contains("actorSubject = null"), first);
        assertTrue(first.contains("actorRole <> 'SYSTEM'"), first);
        assertTrue(first.contains("createdAt < :cutoff"), first);
        assertTrue(second.contains("USER_ACCESS"), second);
        assertTrue(second.contains("beforeJson = null"), second);
        assertTrue(second.contains("afterJson = null"), second);
        assertTrue(second.contains("summary = a.action"), second);
        verify(query, times(2)).setParameter("cutoff", NOW.minusSeconds(365L * 86_400L));
        verify(query).setParameter("marker", "anonymisiert");
    }

    @Test
    void anonymiseDisabledAccessTargetsOnlyDisabledNotYetAnonymisedRows() {
        long changed = service.anonymiseDisabledAccess(NOW, 90);

        assertEquals(7L, changed);
        String hql = hql();
        assertTrue(hql.contains("UserAccessAssignmentEntity"), hql);
        assertTrue(hql.contains("email = null"), hql);
        assertTrue(hql.contains("anon-"), hql);
        assertTrue(hql.contains("not like"), hql);
        assertTrue(hql.contains("updatedAt < :cutoff"), hql);
        assertTrue(hql.contains("status = :disabled"), hql);
        verify(query).setParameter("disabled", UserAccessStatus.DISABLED);
        verify(query).setParameter("cutoff", NOW.minusSeconds(90L * 86_400L));
    }

    private String hql() {
        ArgumentCaptor<String> captor = ArgumentCaptor.forClass(String.class);
        verify(entityManager).createQuery(captor.capture());
        return captor.getValue();
    }
}
