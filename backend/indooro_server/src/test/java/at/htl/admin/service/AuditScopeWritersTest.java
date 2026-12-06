package at.htl.admin.service;

import at.htl.admin.dto.BeaconDtos;
import at.htl.admin.dto.RegionDtos;
import at.htl.admin.dto.StoreDtos;
import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.RegionEntity;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.repository.AuditLogRepository;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.BeaconRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.RegionRepository;
import at.htl.admin.repository.StoreRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Writers pass the store and region of the entry to the audit service (change add-admin-audit-log). */
class AuditScopeWritersTest {

    private final AuditLogService audit = mock(AuditLogService.class);
    private final AdminAccessService access = mock(AdminAccessService.class);
    private final RegionEntity region = new RegionEntity();
    private final StoreEntity store = new StoreEntity();
    private AuditScope storeScope;

    @BeforeEach
    void setUp() {
        region.id = UUID.randomUUID();
        region.code = "AT-OO";
        region.name = "Oberoesterreich";
        region.status = RecordStatus.ACTIVE;
        store.id = UUID.randomUUID();
        store.region = region;
        store.storeCode = "LEO-1";
        store.name = "Filiale";
        store.status = RecordStatus.ACTIVE;
        storeScope = new AuditScope(store.id, region.id);
    }

    private StoreAdminService storeService() {
        StoreAdminService service = new StoreAdminService();
        StoreRepository stores = mock(StoreRepository.class);
        RegionRepository regions = mock(RegionRepository.class);
        service.storeRepository = stores;
        service.regionRepository = regions;
        service.layoutVersionRepository = mock(LayoutVersionRepository.class);
        service.beaconAssignmentRepository = mock(BeaconAssignmentRepository.class);
        service.auditLogRepository = mock(AuditLogRepository.class);
        service.auditLogService = audit;
        service.adminAccessService = access;
        when(stores.findByIdOptional(store.id)).thenReturn(Optional.of(store));
        when(stores.findByStoreCode(any())).thenReturn(Optional.empty());
        when(regions.findByIdOptional(region.id)).thenReturn(Optional.of(region));
        return service;
    }

    private StoreDtos.StoreUpsertRequest storeRequest() {
        return new StoreDtos.StoreUpsertRequest(region.id, "NEU-1", "Neu", "Strasse 1", "4020", "Linz", "AT",
                null, null, null, null);
    }

    @Test
    void storeUpdateCarriesStoreAndRegion() {
        storeService().updateStore(store.id, storeRequest());

        verify(audit).log(eq(storeScope), eq("STORE"), eq(store.id), eq("UPDATE"), anyString(), any(), any());
    }

    @Test
    void storeCreateCarriesTheRegion() {
        storeService().createStore(storeRequest());

        verify(audit).log(argThatRegion(region.id), eq("STORE"), any(), eq("CREATE"), anyString(), isNull(), any());
    }

    @Test
    void storeArchiveCarriesStoreAndRegion() {
        storeService().archiveStore(store.id);

        verify(audit).log(eq(storeScope), eq("STORE"), eq(store.id), eq("ARCHIVE"), anyString(), any(), any());
    }

    @Test
    void storeHistoryReadsTheNewest200EntriesOfTheStore() {
        StoreAdminService service = storeService();
        when(service.auditLogRepository.listForStore(store.id, 200)).thenReturn(List.of());

        assertEquals(List.of(), service.getStoreAudit(store.id));

        verify(service.auditLogRepository).listForStore(store.id, 200);
    }

    @Test
    void regionWritesCarryOnlyTheRegion() {
        RegionAdminService service = new RegionAdminService();
        RegionRepository regions = mock(RegionRepository.class);
        service.regionRepository = regions;
        service.auditLogService = audit;
        service.adminAccessService = access;
        when(regions.findByIdOptional(region.id)).thenReturn(Optional.of(region));
        when(regions.findByCode(any())).thenReturn(Optional.empty());

        service.updateRegion(region.id, new RegionDtos.RegionUpsertRequest("AT-OO", "Neu", null));
        service.archiveRegion(region.id);

        AuditScope regionOnly = AuditScope.ofRegion(region.id);
        verify(audit).log(eq(regionOnly), eq("REGION"), eq(region.id), eq("UPDATE"), anyString(), any(), any());
        verify(audit).log(eq(regionOnly), eq("REGION"), eq(region.id), eq("ARCHIVE"), anyString(), any(), any());
    }

    private BeaconAdminService beaconService(BeaconEntity beacon, BeaconAssignmentEntity assignment) {
        BeaconAdminService service = new BeaconAdminService();
        BeaconRepository beacons = mock(BeaconRepository.class);
        BeaconAssignmentRepository assignments = mock(BeaconAssignmentRepository.class);
        StoreRepository stores = mock(StoreRepository.class);
        service.beaconRepository = beacons;
        service.beaconAssignmentRepository = assignments;
        service.storeRepository = stores;
        service.auditLogService = audit;
        service.adminAccessService = access;
        when(access.currentUser()).thenReturn(new CurrentAdminUser("sub", "admin", null, AdminRole.ADMIN, null));
        when(beacons.findByIdOptional(beacon.id)).thenReturn(Optional.of(beacon));
        when(assignments.findActiveByBeaconId(beacon.id)).thenReturn(Optional.ofNullable(assignment));
        when(stores.findByIdOptional(store.id)).thenReturn(Optional.of(store));
        return service;
    }

    private BeaconEntity beacon() {
        BeaconEntity beacon = new BeaconEntity();
        beacon.id = UUID.randomUUID();
        beacon.beaconCode = "B-1";
        beacon.uuid = "11111111-1111-1111-1111-111111111111";
        beacon.major = 1;
        beacon.minor = 2;
        beacon.identityKey = "11111111-1111-1111-1111-111111111111:1:2";
        return beacon;
    }

    private BeaconAssignmentEntity assignment(BeaconEntity beacon) {
        BeaconAssignmentEntity assignment = new BeaconAssignmentEntity();
        assignment.id = UUID.randomUUID();
        assignment.beacon = beacon;
        assignment.store = store;
        assignment.isActive = true;
        return assignment;
    }

    @Test
    void beaconAssignCarriesTheTargetStore() {
        BeaconEntity beacon = beacon();
        beaconService(beacon, null).assignBeacon(beacon.id, store.id);

        verify(audit).log(eq(storeScope), eq("BEACON"), eq(beacon.id), eq("ASSIGN"), anyString(), isNull(), any());
    }

    @Test
    void beaconReleaseCarriesTheStoreOfTheReleasedAssignment() {
        BeaconEntity beacon = beacon();
        beaconService(beacon, assignment(beacon)).releaseBeacon(beacon.id);

        verify(audit).log(eq(storeScope), eq("BEACON"), eq(beacon.id), eq("RELEASE"), anyString(), any(), any());
    }

    @Test
    void assignedBeaconUpdateAndArchiveCarryTheStore() {
        BeaconEntity beacon = beacon();
        BeaconAdminService service = beaconService(beacon, assignment(beacon));
        BeaconDtos.BeaconCreateRequest request = new BeaconDtos.BeaconCreateRequest("B-1", beacon.uuid, 1, 2, null);

        service.updateBeacon(beacon.id, request);
        service.archiveBeacon(beacon.id);

        verify(audit).log(eq(storeScope), eq("BEACON"), eq(beacon.id), eq("UPDATE"), anyString(), any(), any());
        verify(audit).log(eq(storeScope), eq("BEACON"), eq(beacon.id), eq("ARCHIVE"), anyString(), any(), any());
    }

    @Test
    void freeBeaconUpdateHasNoScope() {
        BeaconEntity beacon = beacon();
        BeaconAdminService service = beaconService(beacon, null);

        service.updateBeacon(beacon.id, new BeaconDtos.BeaconCreateRequest("B-1", beacon.uuid, 1, 2, null));

        verify(audit).log(eq(AuditScope.NONE), eq("BEACON"), eq(beacon.id), eq("UPDATE"), anyString(), any(), any());
    }

    private static AuditScope argThatRegion(UUID regionId) {
        return org.mockito.ArgumentMatchers.argThat(scope -> scope != null && regionId.equals(scope.regionId()));
    }
}
