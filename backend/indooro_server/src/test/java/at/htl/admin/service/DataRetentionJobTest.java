package at.htl.admin.service;

import at.htl.service.LayoutService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Instant;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class DataRetentionJobTest {

    private DataRetentionService retention;
    private LayoutService layoutService;
    private LayoutVersionRetention layoutVersionRetention;
    private DataRetentionJob job;

    @BeforeEach
    void setUp() {
        retention = mock(DataRetentionService.class);
        layoutService = mock(LayoutService.class);
        job = new DataRetentionJob();
        job.dataRetentionService = retention;
        layoutVersionRetention = mock(LayoutVersionRetention.class);
        job.layoutService = layoutService;
        job.layoutVersionRetention = layoutVersionRetention;
        job.upsellCacheDays = 1;
        job.upsellEventsDays = 180;
        job.upsellDismissalsDays = 30;
        job.legacyLayoutVersions = 50;
        job.catalogImportDays = 30;
    }

    @Test
    void runsAllFourPurgesWithConfiguredThresholds() {
        job.purge();

        verify(retention).purgeUpsellCache(any(Instant.class), eq(1));
        verify(retention).purgeUpsellEvents(any(Instant.class), eq(180));
        verify(retention).purgeUpsellDismissals(any(Instant.class), eq(30));
        verify(layoutService).pruneLegacyVersions(50);
    }

    @Test
    void failingUpsellCachePurgeDoesNotStopTheOthers() {
        when(retention.purgeUpsellCache(any(Instant.class), anyInt())).thenThrow(new IllegalStateException("db down"));

        job.purge();

        verify(retention).purgeUpsellEvents(any(Instant.class), eq(180));
        verify(retention).purgeUpsellDismissals(any(Instant.class), eq(30));
        verify(layoutService).pruneLegacyVersions(50);
    }

    @Test
    void failingLegacyPruneDoesNotThrow() {
        when(layoutService.pruneLegacyVersions(anyInt())).thenThrow(new IllegalStateException("opensearch down"));

        job.purge();

        verify(retention).purgeUpsellCache(any(Instant.class), eq(1));
        verify(retention).purgeUpsellEvents(any(Instant.class), eq(180));
        verify(retention).purgeUpsellDismissals(any(Instant.class), eq(30));
    }

    @Test
    void purgesCatalogImportSessionsWithConfiguredDaysAndSurvivesFailure() {
        when(retention.purgeCatalogImports(any(Instant.class), anyInt())).thenThrow(new IllegalStateException("db down"));

        job.purge();

        verify(retention).purgeCatalogImports(any(Instant.class), eq(30));
        verify(layoutService).pruneLegacyVersions(50);
    }

    @Test
    void optInStepsAreSkippedAtZero() {
        job.auditActorDays = 0;
        job.disabledAccessDays = 0;

        job.purge();

        verify(retention, never()).anonymiseAuditActors(any(Instant.class), anyInt());
        verify(retention, never()).anonymiseDisabledAccess(any(Instant.class), anyInt());
        assertNull(job.runLog.last("audit-actors"));
        assertNull(job.runLog.last("disabled-access"));
    }

    @Test
    void optInStepsRunWithConfiguredDaysAndRecordCounts() {
        job.auditActorDays = 365;
        job.disabledAccessDays = 90;
        when(retention.anonymiseAuditActors(any(Instant.class), eq(365))).thenReturn(4L);
        when(retention.anonymiseDisabledAccess(any(Instant.class), eq(90))).thenReturn(2L);

        job.purge();

        assertEquals(4L, job.runLog.last("audit-actors").changed());
        assertTrue(job.runLog.last("audit-actors").ok());
        assertEquals(2L, job.runLog.last("disabled-access").changed());
    }

    @Test
    void failingStepIsRecordedFailedAndOthersOk() {
        when(retention.purgeUpsellEvents(any(Instant.class), anyInt())).thenThrow(new IllegalStateException("db down"));
        when(retention.purgeUpsellCache(any(Instant.class), anyInt())).thenReturn(3L);

        job.purge();

        assertFalse(job.runLog.last("upsell-events").ok());
        assertTrue(job.runLog.last("upsell-cache").ok());
        assertEquals(3L, job.runLog.last("upsell-cache").changed());
        assertTrue(job.runLog.last("upsell-dismissals").ok());
        assertTrue(job.runLog.last("legacy-layout-versions").ok());
    }

    @Test
    void layoutVersionsStepIsSkippedAtZero() {
        job.layoutVersionsPerStore = 0;

        job.purge();

        verify(layoutVersionRetention, never()).purgeAll(anyInt());
        assertNull(job.runLog.last("layout-versions"));
    }

    @Test
    void layoutVersionsStepRunsOnceWithConfiguredCountAndRecordsRows() {
        job.layoutVersionsPerStore = 7;
        when(layoutVersionRetention.purgeAll(7)).thenReturn(9L);

        job.purge();

        verify(layoutVersionRetention, times(1)).purgeAll(7);
        assertEquals(9L, job.runLog.last("layout-versions").changed());
        assertTrue(job.runLog.last("layout-versions").ok());
    }

    @Test
    void failingLayoutVersionsStepIsRecordedFailedAndLaterStepsStillRun() {
        job.layoutVersionsPerStore = 7;
        job.auditActorDays = 365;
        when(layoutVersionRetention.purgeAll(anyInt())).thenThrow(new IllegalStateException("1 store skipped"));

        job.purge();

        assertFalse(job.runLog.last("layout-versions").ok());
        verify(retention).anonymiseAuditActors(any(Instant.class), eq(365));
        assertTrue(job.runLog.last("audit-actors").ok());
    }
}
