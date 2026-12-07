package at.htl.admin.service;

import at.htl.admin.dto.BeaconDtos;
import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.BeaconRepository;
import at.htl.admin.repository.StoreRepository;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/**
 * EP-49: {@code BeaconAdminService.assignBeacon} with the real {@code AdminAccessService} (only the current user is
 * stubbed, stores come from a mocked repository). Store manager and editor of store A may assign inside A; the editor
 * of A is refused for store B and nothing is stored or audited.
 */
class BeaconAssignmentStoreStaffRoleTest {

    private final UUID beaconId = UUID.fromString("a7a7a7a7-0000-0000-0000-0000000000b1");
    private RegionEntity region;
    private StoreEntity storeA;
    private StoreEntity storeB;
    private BeaconEntity beacon;
    private BeaconAssignmentRepository assignments;
    private AuditLogService audit;
    private AdminAccessService access;
    private BeaconAdminService service;

    @BeforeEach
    void setUp() {
        region = new RegionEntity();
        region.id = UUID.randomUUID();
        storeA = store("a7a7a7a7-0000-0000-0000-0000000000a1");
        storeB = store("a7a7a7a7-0000-0000-0000-0000000000a2");
        beacon = new BeaconEntity();
        beacon.id = beaconId;
        beacon.beaconCode = "B-1";
        StoreRepository stores = mock(StoreRepository.class);
        when(stores.findByIdOptional(storeA.id)).thenReturn(Optional.of(storeA));
        when(stores.findByIdOptional(storeB.id)).thenReturn(Optional.of(storeB));
        BeaconRepository beacons = mock(BeaconRepository.class);
        when(beacons.findByIdOptional(beaconId)).thenReturn(Optional.of(beacon));
        assignments = mock(BeaconAssignmentRepository.class);
        when(assignments.findActiveByBeaconId(beaconId)).thenReturn(Optional.empty());
        audit = mock(AuditLogService.class);
        access = spy(new AdminAccessService());
        access.storeRepository = stores;
        service = new BeaconAdminService();
        service.beaconRepository = beacons;
        service.storeRepository = stores;
        service.beaconAssignmentRepository = assignments;
        service.auditLogService = audit;
        service.adminAccessService = access;
    }

    private StoreEntity store(String id) {
        StoreEntity store = new StoreEntity();
        store.id = UUID.fromString(id);
        store.region = region;
        store.name = "Markt";
        return store;
    }

    private void asRoleOfStoreA(AdminRole role) {
        UserAccessAssignmentEntity assignment = new UserAccessAssignmentEntity();
        assignment.role = role.value();
        assignment.store = storeA;
        doReturn(new CurrentAdminUser("subject", "user", null, role, assignment)).when(access).currentUser();
    }

    private void assertAssignedToStoreA() {
        BeaconDtos.BeaconAssignmentResponse response = service.assignBeacon(beaconId, storeA.id);
        assertEquals(storeA.id, response.storeId());
        ArgumentCaptor<BeaconAssignmentEntity> stored = ArgumentCaptor.forClass(BeaconAssignmentEntity.class);
        verify(assignments).persist(stored.capture());
        assertEquals(storeA, stored.getValue().store);
        assertEquals(beacon, stored.getValue().beacon);
        assertTrue(stored.getValue().isActive);
        verify(audit).log(any(at.htl.admin.service.AuditScope.class), org.mockito.ArgumentMatchers.eq("BEACON"), org.mockito.ArgumentMatchers.eq(beaconId),
                org.mockito.ArgumentMatchers.eq("ASSIGN"), any(), any(), any());
    }

    @Test
    void editorAssignsAFreeBeaconToTheOwnStore() {
        asRoleOfStoreA(AdminRole.STORE_EDITOR);
        assertAssignedToStoreA();
    }

    @Test
    void storeManagerAssignsAFreeBeaconToTheOwnStore() {
        asRoleOfStoreA(AdminRole.STORE_MANAGER);
        assertAssignedToStoreA();
    }

    @Test
    void editorAssigningToAnotherStoreIsForbiddenAndNothingIsStored() {
        asRoleOfStoreA(AdminRole.STORE_EDITOR);
        assertThrows(ForbiddenException.class, () -> service.assignBeacon(beaconId, storeB.id));
        verify(assignments, never()).persist(any(BeaconAssignmentEntity.class));
        verifyNoInteractions(audit);
    }

    @Test
    void editorCannotTakeABeaconOverFromAnotherStore() {
        BeaconAssignmentEntity current = new BeaconAssignmentEntity();
        current.beacon = beacon;
        current.store = storeB;
        current.isActive = true;
        when(assignments.findActiveByBeaconId(beaconId)).thenReturn(Optional.of(current));
        asRoleOfStoreA(AdminRole.STORE_EDITOR);

        assertThrows(ForbiddenException.class, () -> service.assignBeacon(beaconId, storeA.id));

        assertTrue(current.isActive);
        verify(assignments, never()).persist(any(BeaconAssignmentEntity.class));
        verifyNoInteractions(audit);
    }
}
