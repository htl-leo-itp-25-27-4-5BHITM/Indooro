package at.htl.admin.service;

import at.htl.admin.dto.BeaconDtos;
import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.dto.StoreDtos;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.entity.UserAccessAssignmentEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.BeaconRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.RegionRepository;
import at.htl.admin.repository.StoreRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.ws.rs.ForbiddenException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

/** The service layer rejects store staff roles before any repository write, even when the resource layer is bypassed. */
class StoreStaffRoleServiceTest {

    private final UUID storeId = UUID.fromString("a7a7a7a7-0000-0000-0000-000000000001");
    private final UUID beaconId = UUID.fromString("a7a7a7a7-0000-0000-0000-000000000002");
    private final UUID layoutId = UUID.fromString("a7a7a7a7-0000-0000-0000-000000000003");

    private AdminAccessService access;
    private StoreRepository stores;
    private LayoutVersionRepository layouts;
    private BeaconRepository beacons;
    private BeaconAssignmentRepository beaconAssignments;
    private AuditLogService audit;
    private RegionEntity region;
    private StoreEntity store;

    @BeforeEach
    void setUp() {
        region = new RegionEntity();
        region.id = UUID.randomUUID();
        store = new StoreEntity();
        store.id = storeId;
        store.region = region;
        stores = mock(StoreRepository.class);
        when(stores.findByIdOptional(storeId)).thenReturn(Optional.of(store));
        layouts = mock(LayoutVersionRepository.class);
        beacons = mock(BeaconRepository.class);
        beaconAssignments = mock(BeaconAssignmentRepository.class);
        audit = mock(AuditLogService.class);
        access = spy(new AdminAccessService());
        access.storeRepository = stores;
    }

    private void asRole(AdminRole role) {
        UserAccessAssignmentEntity assignment = new UserAccessAssignmentEntity();
        assignment.role = role.value();
        assignment.store = store;
        doReturn(new CurrentAdminUser("subject", "user", null, role, assignment)).when(access).currentUser();
    }

    private StoreLayoutAdminService layoutService() {
        StoreLayoutAdminService service = new StoreLayoutAdminService();
        service.layoutVersionRepository = layouts;
        service.beaconAssignmentRepository = beaconAssignments;
        service.storeAdminService = mock(StoreAdminService.class);
        service.objectMapper = new ObjectMapper();
        service.layoutDocumentValidator = mock(at.htl.service.LayoutDocumentValidator.class);
        service.auditLogService = audit;
        service.adminAccessService = access;
        return service;
    }

    @Test
    void viewerCannotSaveOrActivateOrRestoreALayout() throws Exception {
        asRole(AdminRole.STORE_VIEWER);
        StoreLayoutAdminService service = layoutService();
        var request = new LayoutDtos.LayoutSaveRequest("Entwurf", "Notiz", false,
                new ObjectMapper().readTree("{\"elements\":[]}"));
        assertThrows(ForbiddenException.class, () -> service.saveLayoutVersion(storeId, request));
        assertThrows(ForbiddenException.class, () -> service.activateLayoutVersion(storeId, layoutId));
        assertThrows(ForbiddenException.class, () -> service.restoreLayoutVersion(storeId, layoutId, null));
        verify(layouts, never()).persist(any(at.htl.admin.entity.LayoutVersionEntity.class));
        verifyNoInteractions(audit);
    }

    @Test
    void viewerCannotUpdateAssignReleaseOrArchiveABeacon() {
        asRole(AdminRole.STORE_VIEWER);
        BeaconAdminService service = new BeaconAdminService();
        service.beaconRepository = beacons;
        service.storeRepository = stores;
        service.beaconAssignmentRepository = beaconAssignments;
        service.auditLogService = audit;
        service.adminAccessService = access;
        var request = new BeaconDtos.BeaconCreateRequest("B-1", "11111111-2222-3333-4444-555555555555", 1, 1, null);
        assertThrows(ForbiddenException.class, () -> service.updateBeacon(beaconId, request));
        assertThrows(ForbiddenException.class, () -> service.assignBeacon(beaconId, storeId));
        assertThrows(ForbiddenException.class, () -> service.releaseBeacon(beaconId));
        assertThrows(ForbiddenException.class, () -> service.archiveBeacon(beaconId));
        verify(beaconAssignments, never()).persist(any(at.htl.admin.entity.BeaconAssignmentEntity.class));
        verifyNoInteractions(audit);
    }

    @Test
    void editorCannotArchiveABeacon() {
        asRole(AdminRole.STORE_EDITOR);
        var beacon = new at.htl.admin.entity.BeaconEntity();
        beacon.id = beaconId;
        var assignment = new at.htl.admin.entity.BeaconAssignmentEntity();
        assignment.beacon = beacon;
        assignment.store = store;
        when(beacons.findByIdOptional(beaconId)).thenReturn(Optional.of(beacon));
        when(beaconAssignments.findActiveByBeaconId(beaconId)).thenReturn(Optional.of(assignment));
        BeaconAdminService service = new BeaconAdminService();
        service.beaconRepository = beacons;
        service.storeRepository = stores;
        service.beaconAssignmentRepository = beaconAssignments;
        service.auditLogService = audit;
        service.adminAccessService = access;
        assertThrows(ForbiddenException.class, () -> service.archiveBeacon(beaconId));
        verifyNoInteractions(audit);
    }

    @Test
    void viewerCannotPutOrDeleteTheUnderlay() {
        asRole(AdminRole.STORE_VIEWER);
        LayoutUnderlayService service = new LayoutUnderlayService();
        service.repository = mock(at.htl.admin.repository.LayoutUnderlayRepository.class);
        service.access = access;
        service.stores = mock(StoreAdminService.class);
        service.audit = audit;
        assertThrows(ForbiddenException.class, () -> service.save(storeId, null));
        assertThrows(ForbiddenException.class, () -> service.delete(storeId));
        verifyNoInteractions(service.stores, service.repository, audit);
    }

    @Test
    void viewerAndEditorCannotUpdateOrArchiveTheStore() {
        StoreAdminService service = new StoreAdminService();
        service.storeRepository = stores;
        service.regionRepository = mock(RegionRepository.class);
        service.beaconAssignmentRepository = beaconAssignments;
        service.layoutVersionRepository = layouts;
        service.auditLogService = audit;
        service.adminAccessService = access;
        var request = new StoreDtos.StoreUpsertRequest(region.id, "S-1", "Markt", "Gasse 1", "4020", "Linz", "AT",
                null, null, null, null);
        for (AdminRole role : new AdminRole[]{AdminRole.STORE_VIEWER, AdminRole.STORE_EDITOR}) {
            asRole(role);
            assertThrows(ForbiddenException.class, () -> service.updateStore(storeId, request));
            assertThrows(ForbiddenException.class, () -> service.archiveStore(storeId));
        }
        verifyNoInteractions(audit);
        verify(beaconAssignments, never()).listActiveByStoreId(any());
    }
}
