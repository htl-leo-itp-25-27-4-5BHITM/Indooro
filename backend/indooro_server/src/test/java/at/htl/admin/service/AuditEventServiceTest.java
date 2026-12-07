package at.htl.admin.service;

import at.htl.admin.dto.AuditEventDtos;
import at.htl.admin.entity.AuditLogEntity;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.AuditLogRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.ws.rs.BadRequestException;
import jakarta.ws.rs.ForbiddenException;
import jakarta.ws.rs.NotFoundException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

class AuditEventServiceTest {

    private final UUID regionId = UUID.randomUUID();
    private final UUID storeId = UUID.randomUUID();
    private final UUID otherStoreId = UUID.randomUUID();
    private final UUID otherRegionId = UUID.randomUUID();
    private AuditEventService service;
    private AuditLogRepository repository;
    private AdminAccessService access;

    @BeforeEach
    void setUp() {
        service = new AuditEventService();
        repository = mock(AuditLogRepository.class);
        access = mock(AdminAccessService.class);
        service.auditLogRepository = repository;
        service.adminAccessService = access;
        when(repository.listPage(any(), any(), anyInt())).thenReturn(List.of());
    }

    private CurrentAdminUser user(AdminRole role) {
        UserAccessAssignmentEntity assignment = new UserAccessAssignmentEntity();
        RegionEntity region = new RegionEntity();
        region.id = regionId;
        StoreEntity store = new StoreEntity();
        store.id = storeId;
        store.region = region;
        if (role == AdminRole.REGION_MANAGER) {
            assignment.region = region;
        } else if (role == AdminRole.STORE_MANAGER) {
            assignment.store = store;
        }
        CurrentAdminUser current = new CurrentAdminUser("sub", "user", null, role, role == AdminRole.ADMIN ? null : assignment);
        when(access.currentUser()).thenReturn(current);
        return current;
    }

    private AuditLogRepository.Filter list(UUID store, UUID region) {
        service.list(store, region, null, null, null, null, null, null, null);
        ArgumentCaptor<AuditLogRepository.Filter> captor = ArgumentCaptor.forClass(AuditLogRepository.Filter.class);
        verify(repository).listPage(captor.capture(), any(), anyInt());
        return captor.getValue();
    }

    private static AuditLogEntity row(UUID store, UUID region, String type) {
        AuditLogEntity row = new AuditLogEntity();
        row.id = UUID.randomUUID();
        row.createdAt = Instant.parse("2026-12-06T10:15:30.123456Z");
        row.entityType = type;
        row.entityId = UUID.randomUUID();
        row.action = "UPDATE";
        row.summary = "x";
        row.actorRole = "admin";
        row.actorLabel = "erik";
        row.actorSubject = "sub-erik";
        row.storeId = store;
        row.regionId = region;
        return row;
    }

    @Test
    void adminHasNoScopeRestriction() {
        user(AdminRole.ADMIN);

        AuditLogRepository.Filter filter = list(null, null);

        assertNull(filter.storeId());
        assertNull(filter.regionId());
        assertFalse(filter.adminOnlyHidden());
    }

    @Test
    void adminRequestedFiltersAreKept() {
        user(AdminRole.ADMIN);

        AuditLogRepository.Filter filter = list(otherStoreId, otherRegionId);

        assertEquals(otherStoreId, filter.storeId());
        assertEquals(otherRegionId, filter.regionId());
    }

    @Test
    void regionManagerIsForcedToTheOwnRegionAndHidesAdminOnlyRows() {
        user(AdminRole.REGION_MANAGER);

        AuditLogRepository.Filter filter = list(null, null);

        assertEquals(regionId, filter.regionId());
        assertNull(filter.storeId());
        assertTrue(filter.adminOnlyHidden());
    }

    @Test
    void storeManagerIsForcedToTheOwnStore() {
        user(AdminRole.STORE_MANAGER);

        AuditLogRepository.Filter filter = list(null, null);

        assertEquals(storeId, filter.storeId());
        assertNull(filter.regionId());
        assertTrue(filter.adminOnlyHidden());
    }

    @Test
    void storeOutsideTheScopeIsForbiddenAndNothingIsQueried() {
        user(AdminRole.STORE_MANAGER);
        doThrow(new ForbiddenException("Kein Zugriff auf diese Filiale.")).when(access).requireStoreAccess(otherStoreId);

        assertThrows(ForbiddenException.class, () -> service.list(otherStoreId, null, null, null, null, null, null, null, null));

        verifyNoInteractions(repository);
    }

    @Test
    void regionOutsideTheScopeIsForbidden() {
        user(AdminRole.REGION_MANAGER);
        doThrow(new ForbiddenException("Kein Zugriff auf diese Region.")).when(access).requireRegionAccess(otherRegionId);

        assertThrows(ForbiddenException.class, () -> service.list(null, otherRegionId, null, null, null, null, null, null, null));

        verifyNoInteractions(repository);
    }

    @Test
    void invalidInputGivesBadRequest() {
        user(AdminRole.ADMIN);
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null, "gestern", null, null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null, null, "2026-13-45", null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null,
                "2026-12-06T10:00:00Z", "2026-12-06T10:00:00Z", null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null,
                "2026-12-07T00:00:00Z", "2026-12-06T00:00:00Z", null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null, null, null, 0, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null, null, null, 101, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, "X".repeat(41), null, null, null, null, null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, "X".repeat(41), null, null, null, null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, "a".repeat(121), null, null, null, null));
        assertThrows(BadRequestException.class, () -> service.list(null, null, null, null, null, null, null, null, "!!!"));
        verifyNoInteractions(repository);
    }

    @Test
    void validFiltersAreHandedToTheRepository() {
        user(AdminRole.ADMIN);

        service.list(null, null, " BEACON ", "ASSIGN", " Erik ", "2026-12-01T00:00:00Z", "2026-12-07T00:00:00Z", 10, null);

        ArgumentCaptor<AuditLogRepository.Filter> captor = ArgumentCaptor.forClass(AuditLogRepository.Filter.class);
        ArgumentCaptor<Integer> fetch = ArgumentCaptor.forClass(Integer.class);
        verify(repository).listPage(captor.capture(), any(), fetch.capture());
        assertEquals("BEACON", captor.getValue().entityType());
        assertEquals("ASSIGN", captor.getValue().action());
        assertEquals("Erik", captor.getValue().actorPrefix());
        assertEquals(Instant.parse("2026-12-01T00:00:00Z"), captor.getValue().from());
        assertEquals(Instant.parse("2026-12-07T00:00:00Z"), captor.getValue().to());
        assertEquals(11, fetch.getValue());
    }

    @Test
    void cursorRoundTripKeepsMicrosecondPrecisionAndId() {
        AuditLogEntity row = row(storeId, regionId, "STORE");

        AuditLogRepository.Cursor decoded = AuditEventService.decodeCursor(AuditEventService.encodeCursor(row));

        assertEquals(row.createdAt, decoded.createdAt());
        assertEquals(row.id, decoded.id());
    }

    @Test
    void malformedCursorsAreRejected() {
        assertNull(AuditEventService.decodeCursor(null));
        assertNull(AuditEventService.decodeCursor(" "));
        for (String bad : List.of("not base64 !", "bm8tY29sb24", "MTIzOm5vdC1hLXV1aWQ", "YWJjOjAwMDAwMDAwLTAwMDAtMDAwMC0wMDAwLTAwMDAwMDAwMDAwMA")) {
            assertThrows(BadRequestException.class, () -> AuditEventService.decodeCursor(bad), bad);
        }
    }

    @Test
    void pageFetchesOneExtraRowAndSetsNextCursorOnlyWhenMoreExist() {
        user(AdminRole.ADMIN);
        List<AuditLogEntity> rows = new ArrayList<>();
        for (int i = 0; i < 3; i++) {
            AuditLogEntity r = row(storeId, regionId, "STORE");
            r.createdAt = r.createdAt.minusSeconds(i);
            rows.add(r);
        }
        when(repository.listPage(any(), any(), anyInt())).thenReturn(rows);

        AuditEventDtos.AuditEventPage page = service.list(null, null, null, null, null, null, null, 2, null);

        assertEquals(2, page.entries().size());
        assertNotNull(page.nextCursor());
        AuditLogRepository.Cursor next = AuditEventService.decodeCursor(page.nextCursor());
        assertEquals(rows.get(1).id, next.id());
        assertEquals(rows.get(1).createdAt, next.createdAt());

        when(repository.listPage(any(), any(), anyInt())).thenReturn(rows.subList(0, 2));
        AuditEventDtos.AuditEventPage last = service.list(null, null, null, null, null, null, null, 2, null);
        assertEquals(2, last.entries().size());
        assertNull(last.nextCursor());
    }

    @Test
    void listDoesNotExposeTheActorSubject() {
        user(AdminRole.ADMIN);
        when(repository.listPage(any(), any(), anyInt())).thenReturn(List.of(row(storeId, regionId, "STORE")));

        AuditEventDtos.AuditEvent event = service.list(null, null, null, null, null, null, null, null, null).entries().get(0);

        assertEquals("erik", event.actorLabel());
        assertEquals(storeId, event.storeId());
        assertTrue(java.util.Arrays.stream(AuditEventDtos.AuditEvent.class.getRecordComponents())
                .noneMatch(component -> component.getName().equals("actorSubject")));
    }

    @Test
    void detailCutsSnapshotsAboveTheCapAndKeepsTheOthers() throws Exception {
        user(AdminRole.ADMIN);
        ObjectMapper mapper = new ObjectMapper();
        AuditLogEntity row = row(storeId, regionId, "LAYOUT");
        String atCap = "x".repeat(AuditEventService.MAX_SNAPSHOT_BYTES - 2);
        String overCap = "x".repeat(AuditEventService.MAX_SNAPSHOT_BYTES - 1);
        row.beforeJson = mapper.readTree("\"" + atCap + "\"");
        row.afterJson = mapper.readTree("\"" + overCap + "\"");
        assertEquals(AuditEventService.MAX_SNAPSHOT_BYTES, row.beforeJson.toString().length());
        when(repository.findScoped(row.id)).thenReturn(Optional.of(row));

        AuditEventDtos.AuditEventDetail detail = service.get(row.id);

        assertEquals(row.beforeJson, detail.before());
        assertFalse(detail.beforeTruncated());
        assertNull(detail.after());
        assertTrue(detail.afterTruncated());
    }

    @Test
    void detailMeasuresBytesNotCharacters() throws Exception {
        user(AdminRole.ADMIN);
        AuditLogEntity row = row(storeId, regionId, "LAYOUT");
        row.afterJson = new ObjectMapper().readTree("\"" + "ä".repeat(AuditEventService.MAX_SNAPSHOT_BYTES / 2) + "\"");
        when(repository.findScoped(row.id)).thenReturn(Optional.of(row));

        assertTrue(service.get(row.id).afterTruncated());
    }

    @Test
    void detailShowsTheActorSubjectToAdminsOnly() {
        AuditLogEntity row = row(storeId, regionId, "STORE");
        when(repository.findScoped(row.id)).thenReturn(Optional.of(row));

        user(AdminRole.ADMIN);
        assertEquals("sub-erik", service.get(row.id).actorSubject());
        user(AdminRole.REGION_MANAGER);
        assertNull(service.get(row.id).actorSubject());
        user(AdminRole.STORE_MANAGER);
        assertNull(service.get(row.id).actorSubject());
    }

    @Test
    void detailOutsideTheScopeIsNotFound() {
        AuditLogEntity foreignStore = row(otherStoreId, regionId, "BEACON");
        AuditLogEntity foreignRegion = row(otherStoreId, otherRegionId, "STORE");
        AuditLogEntity global = row(null, null, "CATEGORY");
        AuditLogEntity userAccess = row(storeId, regionId, "USER_ACCESS");
        for (AuditLogEntity r : List.of(foreignStore, foreignRegion, global, userAccess)) {
            when(repository.findScoped(r.id)).thenReturn(Optional.of(r));
        }

        user(AdminRole.STORE_MANAGER);
        for (AuditLogEntity r : List.of(foreignStore, foreignRegion, global, userAccess)) {
            assertThrows(NotFoundException.class, () -> service.get(r.id), r.entityType);
        }
        user(AdminRole.REGION_MANAGER);
        for (AuditLogEntity r : List.of(foreignRegion, global, userAccess)) {
            assertThrows(NotFoundException.class, () -> service.get(r.id), r.entityType);
        }
        assertEquals(foreignStore.id, service.get(foreignStore.id).id(), "same region, other store: visible to the region manager");
        user(AdminRole.ADMIN);
        for (AuditLogEntity r : List.of(foreignStore, foreignRegion, global, userAccess)) {
            assertEquals(r.id, service.get(r.id).id());
        }
    }

    @Test
    void unknownIdIsNotFound() {
        user(AdminRole.ADMIN);
        when(repository.findScoped(any())).thenReturn(Optional.empty());

        assertThrows(NotFoundException.class, () -> service.get(UUID.randomUUID()));
    }
}
