package at.htl.admin.service;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Instant;

import static org.junit.jupiter.api.Assertions.assertDoesNotThrow;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class ErrorLogRetentionJobTest {

    private ErrorLogService service;
    private ErrorLogRetentionJob job;

    @BeforeEach
    void setUp() {
        service = mock(ErrorLogService.class);
        job = new ErrorLogRetentionJob();
        job.errorLogService = service;
        job.retentionDays = 30;
        job.maxRows = 50_000;
        job.runLog = new RetentionRunLog();
    }

    @Test
    void recordsSumOfExpiredAndOverflow() {
        when(service.purgeRetained(anyInt(), anyInt(), any(Instant.class)))
                .thenReturn(new ErrorLogService.RetentionResult(7, 3));

        job.purge();

        RetentionRunLog.RunResult run = job.runLog.last("error-logs");
        assertEquals(10, run.changed());
        assertTrue(run.ok());
    }

    @Test
    void failureIsRecordedAndNotThrown() {
        when(service.purgeRetained(anyInt(), anyInt(), any(Instant.class))).thenThrow(new IllegalStateException("db down"));

        assertDoesNotThrow(job::purge);

        assertFalse(job.runLog.last("error-logs").ok());
    }
}
