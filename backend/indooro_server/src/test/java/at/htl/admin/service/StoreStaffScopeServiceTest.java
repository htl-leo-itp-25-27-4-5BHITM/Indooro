package at.htl.admin.service;

import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.AuditLogRepository;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.BeaconRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.RegionRepository;
import at.htl.admin.repository.StoreRepository;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Store staff roles (viewer, editor) against the real access and store/beacon services: the store list is cut to the
 * own store and a beacon cannot be assigned to another store. Only the repositories are mocked.
 */
class StoreStaffScopeServiceTest {

    private final UUID regionId = UUID.fromString("11111111-1111-1111-1111-111111111111");
    private final UUID storeAId = UUID.fromString("33333333-3333-3333-3333-333333333333");
    private final UUID storeBId = UUID.fromString("44444444-4444-4444-4444-444444444444");
    private final UUID beaconId = UUID.fromString("55555555-5555-5555-5555-555555555555");

    private StoreEntity storeA;
    private StoreEntity storeB;
    private BeaconEntity beacon;
    private AdminAccessService access;
    private StoreRepository storeRepository;
    private BeaconAssignmentRepository assignmentRepository;
    private StoreAdminService storeService;
    private BeaconAdminService beaconService;

    @BeforeEach
    void setUp() {
        RegionEntity region = new RegionEntity();
        region.id = regionId;
        region.name = "Region";
        region.code = "R";
        storeA = store(storeAId, "S-A", region);
        storeB = store(storeBId, "S-B", region);
        beacon = new BeaconEntity();
        beacon.id = beaconId;
        beacon.status = RecordStatus.ACTIVE;

        storeRepository = mock(StoreRepository.class);
        when(storeRepository.findByIdOptional(storeAId)).thenReturn(Optional.of(storeA));
        when(storeRepository.findByIdOptional(storeBId)).thenReturn(Optional.of(storeB));
        access = spy(new AdminAccessService());
        access.storeRepository = storeRepository;

        storeService = new StoreAdminService();
        storeService.storeRepository = storeRepository;
        storeService.regionRepository = mock(RegionRepository.class);
        storeService.beaconAssignmentRepository = mock(BeaconAssignmentRepository.class);
        storeService.layoutVersionRepository = mock(LayoutVersionRepository.class);
        storeService.auditLogRepository = mock(AuditLogRepository.class);
        storeService.auditLogService = mock(AuditLogService.class);
        storeService.adminAccessService = access;

        assignmentRepository = mock(BeaconAssignmentRepository.class);
        beaconService = new BeaconAdminService();
        beaconService.adminAccessService = access;
        beaconService.storeRepository = storeRepository;
        beaconService.beaconAssignmentRepository = assignmentRepository;
        BeaconRepository beacons = mock(BeaconRepository.class);
        when(beacons.findByIdOptional(beaconId)).thenReturn(Optional.of(beacon));
        beaconService.beaconRepository = beacons;
        beaconService.auditLogService = mock(AuditLogService.class);
        when(assignmentRepository.findActiveByBeaconId(beaconId)).thenReturn(Optional.empty());
    }

    @Test
    void viewerAndEditorListOnlyTheirOwnStore() {
        // the repository answers like the database: it honours the storeId predicate of the generated query
        when(storeRepository.listPageIds(anyString(), anyMap(), anyString(), anyInt(), anyInt())).thenAnswer(call -> {
            String where = call.getArgument(0);
            Map<String, Object> params = call.getArgument(1);
            return List.of(storeA, storeB).stream()
                    .filter(s -> !where.contains("s.id = :storeId") || s.id.equals(params.get("storeId")))
                    .map(s -> s.id).toList();
        });
        when(storeRepository.countWhere(anyString(), anyMap())).thenAnswer(call -> {
            String where = call.getArgument(0);
            return where.contains("s.id = :storeId") ? 1L : 2L;
        });
        when(storeRepository.listWithRegionByIds(any())).thenAnswer(call -> {
            Collection<UUID> ids = call.getArgument(0);
            return List.of(storeA, storeB).stream().filter(s -> ids.contains(s.id)).toList();
        });

        for (AdminRole role : new AdminRole[]{AdminRole.STORE_VIEWER, AdminRole.STORE_EDITOR}) {
            asStaff(role, storeA);
            var result = storeService.listStores(null, null, null, null, null, 0, 20);
            assertEquals(List.of("S-A"), result.content().stream().map(s -> s.storeCode()).toList(), role.value());
            assertEquals(1L, result.totalElements(), role.value());
        }
        asUser(new CurrentAdminUser("admin", "admin", null, AdminRole.ADMIN, null));
        assertEquals(2L, storeService.listStores(null, null, null, null, null, 0, 20).totalElements());
    }

    @Test
    void editorAssigningABeaconToAnotherStoreIsForbiddenAndAssignsNothing() {
        asStaff(AdminRole.STORE_EDITOR, storeA);

        assertThrows(ForbiddenException.class, () -> beaconService.assignBeacon(beaconId, storeBId));

        verify(assignmentRepository, never()).persist(any(BeaconAssignmentEntity.class));
    }

    @Test
    void editorAssigningABeaconToTheOwnStoreIsAllowed() {
        asStaff(AdminRole.STORE_EDITOR, storeA);

        assertEquals(storeAId, beaconService.assignBeacon(beaconId, storeAId).storeId());

        verify(assignmentRepository).persist(any(BeaconAssignmentEntity.class));
    }

    private void asStaff(AdminRole role, StoreEntity store) {
        UserAccessAssignmentEntity assignment = new UserAccessAssignmentEntity();
        assignment.role = role.value();
        assignment.store = store;
        asUser(new CurrentAdminUser("sub", "user", null, role, assignment));
    }

    private void asUser(CurrentAdminUser user) {
        doReturn(user).when(access).currentUser();
    }

    private static StoreEntity store(UUID id, String code, RegionEntity region) {
        StoreEntity store = new StoreEntity();
        store.id = id;
        store.storeCode = code;
        store.name = "Filiale " + code;
        store.city = "Linz";
        store.status = RecordStatus.ACTIVE;
        store.region = region;
        return store;
    }
}
