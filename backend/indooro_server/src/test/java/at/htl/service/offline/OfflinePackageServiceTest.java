package at.htl.service.offline;

import at.htl.admin.dto.MobileDtos;
import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.StoreRepository;
import at.htl.admin.service.MobileStoreService;
import at.htl.model.Product;
import at.htl.service.offline.OfflinePackageBuilder.BuiltManifest;
import at.htl.service.offline.OfflinePackageBuilder.BuiltPart;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.quarkus.test.InjectMock;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.inject.Inject;
import jakarta.ws.rs.NotFoundException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

@QuarkusTest
class OfflinePackageServiceTest {

    private static final UUID STORE_ID = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
    private static final UUID LAYOUT_ID = UUID.fromString("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa");
    private static final String UUID_HEX = "0123456789abcdef0123456789abcdef";

    @Inject
    OfflinePackageService service;

    @Inject
    ObjectMapper mapper;

    @InjectMock
    MobileStoreService mobileStoreService;

    @InjectMock
    BeaconAssignmentRepository assignments;

    @InjectMock
    StoreRepository stores;

    @InjectMock
    StoreCatalogueExcerptReader reader;

    private StoreEntity store;

    @BeforeEach
    void setUp() {
        store = new StoreEntity();
        store.id = STORE_ID;
        store.storeCode = "S1";
        store.status = RecordStatus.ACTIVE;
        when(stores.findByIdOptional(STORE_ID)).thenReturn(Optional.of(store));
        when(assignments.listActiveByStoreId(STORE_ID)).thenReturn(List.of());
        when(reader.read("S1")).thenReturn(new StoreCatalogueExcerptReader.Excerpt(
                List.of(new Product(2, "Brot", 2.5, "2/1/1/1"), new Product(1, "Milch", 1.29, "1/1/1/1")), false));
    }

    private MobileDtos.MobileLayoutResponse activeLayout(String json) throws Exception {
        return new MobileDtos.MobileLayoutResponse(STORE_ID, LAYOUT_ID, "ACTIVE", false, mapper.readTree(json));
    }

    private void stubLayout(MobileDtos.MobileLayoutResponse response) {
        when(mobileStoreService.getCurrentLayoutWithEtag(STORE_ID))
                .thenReturn(new MobileStoreService.LayoutWithEtag(response, "etag"));
    }

    private BeaconAssignmentEntity assignment(String code, RecordStatus status, String uuid) {
        BeaconEntity beacon = new BeaconEntity();
        beacon.beaconCode = code;
        beacon.uuid = uuid;
        beacon.major = 1;
        beacon.minor = 1;
        beacon.status = status;
        BeaconAssignmentEntity assignment = new BeaconAssignmentEntity();
        assignment.beacon = beacon;
        return assignment;
    }

    @Test
    void layoutPartEqualsTheLayoutRouteBodyForAnActiveStore() throws Exception {
        MobileDtos.MobileLayoutResponse response = activeLayout("{\"z\":1,\"a\":[1,2]}");
        stubLayout(response);

        BuiltPart part = service.part(STORE_ID, "layout");

        assertEquals(mapper.valueToTree(response), mapper.readTree(part.bytes()));
    }

    @Test
    void layoutPartForADefaultStore() throws Exception {
        stubLayout(new MobileDtos.MobileLayoutResponse(STORE_ID, null, "DEFAULT", true, mapper.readTree("{\"k\":1}")));

        JsonNode json = mapper.readTree(service.part(STORE_ID, "layout").bytes());

        assertEquals("DEFAULT", json.get("source").asText());
        assertTrue(json.get("fallback").asBoolean());
        assertTrue(json.get("layoutId").isNull());
    }

    @Test
    void sameLayoutIdWithChangedLayoutJsonGivesANewLayoutVersion() throws Exception {
        stubLayout(activeLayout("{\"a\":1}"));
        BuiltPart before = service.part(STORE_ID, "layout");
        stubLayout(activeLayout("{\"a\":2}"));
        BuiltPart after = service.part(STORE_ID, "layout");

        assertNotEquals(before.version(), after.version());
    }

    @Test
    void beaconAssignmentChangeChangesOnlyTheBeaconsVersionAndThePackageVersion() throws Exception {
        stubLayout(activeLayout("{\"a\":1}"));
        BuiltManifest before = service.manifest(STORE_ID);

        when(assignments.listActiveByStoreId(STORE_ID)).thenReturn(List.of(assignment("B-1", RecordStatus.ACTIVE, UUID_HEX)));
        BuiltManifest after = service.manifest(STORE_ID);

        assertEquals(before.manifest().parts().get(0).version(), after.manifest().parts().get(0).version());
        assertNotEquals(before.manifest().parts().get(1).version(), after.manifest().parts().get(1).version());
        assertEquals(before.manifest().parts().get(2).version(), after.manifest().parts().get(2).version());
        assertNotEquals(before.manifest().packageVersion(), after.manifest().packageVersion());
        assertEquals(1, after.manifest().parts().get(1).count());
        assertEquals(2, after.manifest().parts().get(2).count());
    }

    @Test
    void identicalDataGivesIdenticalManifestBytes() throws Exception {
        stubLayout(activeLayout("{\"a\":1}"));
        assertArrayEquals(service.manifest(STORE_ID).bytes(), service.manifest(STORE_ID).bytes());
    }

    @Test
    void archivedBeaconsAreLeftOut() throws Exception {
        stubLayout(activeLayout("{}"));
        when(assignments.listActiveByStoreId(STORE_ID)).thenReturn(List.of(
                assignment("B-1", RecordStatus.ACTIVE, UUID_HEX),
                assignment("B-2", RecordStatus.ARCHIVED, UUID_HEX)));

        JsonNode json = mapper.readTree(service.part(STORE_ID, "beacons").bytes());

        assertEquals(1, json.get("beacons").size());
        assertEquals("B-1", json.get("beacons").get(0).get("beaconCode").asText());
    }

    @Test
    void cataloguePartIsSortedAndUsesTheStoreCode() throws Exception {
        stubLayout(activeLayout("{}"));

        JsonNode json = mapper.readTree(service.part(STORE_ID, "catalogue").bytes());

        assertEquals("S1", json.get("storeCode").asText());
        assertEquals(1, json.get("products").get(0).get("id").asInt());
        assertEquals(2, json.get("products").get(1).get("id").asInt());
    }

    @Test
    void relocationBetweenTwoBuildsChangesOnlyTheCatalogueAndPackageVersion() throws Exception {
        stubLayout(activeLayout("{\"a\":1}"));
        AtomicLong now = new AtomicLong(0);
        OfflinePackageService timed = new OfflinePackageService();
        timed.mobileStoreService = mobileStoreService;
        timed.beaconAssignmentRepository = assignments;
        timed.storeRepository = stores;
        timed.catalogueReader = reader;
        timed.catalogueCache = new CatalogueExcerptCache(30_000, 20, now::get);
        timed.objectMapper = mapper;

        BuiltManifest before = timed.manifest(STORE_ID);

        Product relocated = new Product(2, "Brot", 2.5, "2/1/1/1");
        relocated.setAvailability("RELOCATED");
        relocated.setRelocatedLayoutCode("5/2/1/1");
        when(reader.read("S1")).thenReturn(new StoreCatalogueExcerptReader.Excerpt(
                List.of(relocated, new Product(1, "Milch", 1.29, "1/1/1/1")), false));

        now.addAndGet(29_999);
        assertEquals(before.manifest().packageVersion(), timed.manifest(STORE_ID).manifest().packageVersion(),
                "within the time to live");
        now.addAndGet(1);
        BuiltManifest after = timed.manifest(STORE_ID);

        assertEquals(before.manifest().parts().get(0).version(), after.manifest().parts().get(0).version());
        assertEquals(before.manifest().parts().get(1).version(), after.manifest().parts().get(1).version());
        assertNotEquals(before.manifest().parts().get(2).version(), after.manifest().parts().get(2).version());
        assertNotEquals(before.manifest().packageVersion(), after.manifest().packageVersion());
        assertEquals(2, after.manifest().parts().get(2).count());
        JsonNode products = mapper.readTree(timed.part(STORE_ID, "catalogue").bytes()).get("products");
        assertEquals("5/2/1/1", products.get(1).get("layoutCode").asText());
    }

    @Test
    void inactiveOrUnknownStoreGivesNotFound() {
        when(mobileStoreService.getCurrentLayoutWithEtag(any())).thenThrow(new NotFoundException("Filiale ist nicht aktiv."));

        assertThrows(NotFoundException.class, () -> service.manifest(STORE_ID));
        assertThrows(NotFoundException.class, () -> service.part(STORE_ID, "beacons"));
        assertThrows(NotFoundException.class, () -> service.part(STORE_ID, "catalogue"));
    }

    @Test
    void unknownPartGivesNotFound() throws Exception {
        stubLayout(activeLayout("{}"));
        NotFoundException e = assertThrows(NotFoundException.class, () -> service.part(STORE_ID, "recipes"));
        assertEquals("Teil nicht gefunden.", e.getMessage());
    }

    @Test
    void catalogueFailureDoesNotBlockLayoutAndBeacons() throws Exception {
        stubLayout(activeLayout("{}"));
        when(reader.read("S1")).thenThrow(new CatalogueUnavailableException("down", null));

        assertEquals("layout", service.part(STORE_ID, "layout").name());
        assertEquals("beacons", service.part(STORE_ID, "beacons").name());
        assertThrows(CatalogueUnavailableException.class, () -> service.part(STORE_ID, "catalogue"));
        assertThrows(CatalogueUnavailableException.class, () -> service.manifest(STORE_ID));
    }
}
