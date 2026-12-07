package at.htl.admin.service;

import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.LayoutVersionEntity;
import at.htl.admin.entity.LayoutVersionStatus;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.service.DefaultLayoutProvider;
import at.htl.service.LayoutDocumentValidator;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.ws.rs.BadRequestException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** EP-13: an import is never saved as, or activated into, an ACTIVE layout (server-side guard). */
class StoreLayoutImportGuardTest {

    private static final String SHA = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
    private final UUID storeId = UUID.fromString("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
    private final UUID regionId = UUID.fromString("cccccccc-cccc-cccc-cccc-cccccccccccc");
    private final AuditScope scope = new AuditScope(storeId, regionId);
    private final ObjectMapper mapper = new ObjectMapper();
    private final List<LayoutVersionEntity> versions = new ArrayList<>();
    private StoreLayoutAdminService service;
    private AuditLogService audit;

    @BeforeEach
    void setUp() {
        StoreEntity store = new StoreEntity();
        store.id = storeId;
        store.name = "Testmarkt";
        store.region = new at.htl.admin.entity.RegionEntity();
        store.region.id = regionId;
        store.status = RecordStatus.ACTIVE;

        LayoutVersionRepository repository = mock(LayoutVersionRepository.class);
        when(repository.findActiveByStoreId(storeId)).thenAnswer(call ->
                versions.stream().filter(v -> v.status == LayoutVersionStatus.ACTIVE).findFirst());
        when(repository.nextVersionNo(storeId)).thenAnswer(call ->
                versions.stream().mapToInt(v -> v.versionNo).max().orElse(0) + 1);
        doAnswer(call -> {
            LayoutVersionEntity version = call.getArgument(0, LayoutVersionEntity.class);
            version.id = UUID.randomUUID();
            version.createdAt = Instant.now();
            versions.add(version);
            return null;
        }).when(repository).persist(any(LayoutVersionEntity.class));

        StoreAdminService storeAdmin = mock(StoreAdminService.class);
        when(storeAdmin.lockStore(storeId)).thenReturn(store);

        BeaconAssignmentRepository assignments = mock(BeaconAssignmentRepository.class);
        when(assignments.listActiveByStoreId(storeId)).thenReturn(List.<BeaconAssignmentEntity>of());

        audit = mock(AuditLogService.class);
        when(audit.currentActor()).thenReturn(AuditLogService.Actor.SYSTEM);

        service = new StoreLayoutAdminService();
        service.layoutVersionRepository = repository;
        service.layoutPublicationRepository = org.mockito.Mockito.mock(at.htl.admin.repository.LayoutPublicationRepository.class);
        service.beaconAssignmentRepository = assignments;
        service.storeAdminService = storeAdmin;
        service.adminAccessService = mock(AdminAccessService.class);
        service.auditLogService = audit;
        service.objectMapper = mapper;
        service.defaultLayoutProvider = new DefaultLayoutProvider(mapper);
        service.layoutDocumentValidator = new LayoutDocumentValidator();
    }

    private JsonNode layout() throws Exception {
        return mapper.readTree("{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":40,\"height\":60},\"elements\":[{\"id\":1,\"type\":\"shelf\",\"x\":1,\"y\":2,\"width\":3,\"height\":4}],\"exportDate\":\"2026-10-11\"}");
    }

    private LayoutDtos.ImportSource source() {
        return new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, 40, 28);
    }

    private LayoutDtos.LayoutSaveRequest request(Boolean activate, LayoutDtos.ImportSource importSource) throws Exception {
        return new LayoutDtos.LayoutSaveRequest("Import", "Test", activate, layout(), importSource);
    }

    @Test
    void activationAttemptWithImportSourceIsRejectedWhenActivateIsOmitted() throws Exception {
        // store without an active layout: legacy behaviour would activate, an import must not
        BadRequestException error = assertThrows(BadRequestException.class,
                () -> service.saveLayoutVersion(storeId, request(null, source())));
        assertEquals("Importierte Layouts werden nur als Entwurf gespeichert.", error.getMessage());
        assertTrue(versions.isEmpty());
        verify(audit, org.mockito.Mockito.never()).log(any(), any(), any(), any(), any(), any());
        verify(audit, org.mockito.Mockito.never()).log(any(AuditScope.class), any(), any(), any(), any(), any(), any());
    }

    @Test
    void activationAttemptWithImportSourceIsRejectedWhenActivateIsTrue() throws Exception {
        service.saveLayoutVersion(storeId, request(true, null));
        assertThrows(BadRequestException.class, () -> service.saveLayoutVersion(storeId, request(true, source())));
        assertEquals(1, versions.size());
        assertEquals(LayoutVersionStatus.ACTIVE, versions.get(0).status);
    }

    @Test
    void draftWithImportSourceKeepsTheActiveVersionAndAuditsTheSource() throws Exception {
        LayoutDtos.StoreLayoutResponse active = service.saveLayoutVersion(storeId, request(true, null));
        LayoutDtos.StoreLayoutResponse draft = service.saveLayoutVersion(storeId, request(false, source()));

        assertEquals("DRAFT", draft.status());
        assertEquals(2, draft.versionNo());
        assertNull(draft.activatedAt());
        assertEquals(LayoutVersionStatus.ACTIVE, versions.get(0).status);
        assertEquals(active.layoutId(), versions.get(0).id);
        assertEquals(LayoutVersionStatus.DRAFT, versions.get(1).status);

        ArgumentCaptor<Object> after = ArgumentCaptor.forClass(Object.class);
        ArgumentCaptor<String> summary = ArgumentCaptor.forClass(String.class);
        verify(audit).log(eq(scope), eq("LAYOUT"), eq(draft.layoutId()), eq("CREATE"), summary.capture(), eq(null), after.capture());
        assertEquals("Layout-Entwurf aus Grundrissdatei importiert", summary.getValue());
        LayoutDtos.ImportedLayoutAudit payload = (LayoutDtos.ImportedLayoutAudit) after.getValue();
        assertEquals("plan.svg", payload.importSource().fileName());
        assertEquals(SHA, payload.importSource().sha256());
        assertEquals(40, payload.importSource().proposalCount());
        assertEquals(draft.layoutId(), payload.layout().layoutId());
    }

    @Test
    void legacyClientWithoutImportSourceStillActivatesTheFirstSave() throws Exception {
        LayoutDtos.StoreLayoutResponse first = service.saveLayoutVersion(storeId, request(null, null));
        assertEquals("ACTIVE", first.status());
        verify(audit).log(eq(scope), eq("LAYOUT"), eq(first.layoutId()), eq("ACTIVATE"), eq("Layout-Version gespeichert"), eq(null), any());
    }

    @Test
    void fourArgumentConstructorStaysAvailableAndHasNoImportSource() throws Exception {
        LayoutDtos.LayoutSaveRequest legacy = new LayoutDtos.LayoutSaveRequest("a", "b", false, layout());
        assertNull(legacy.importSource());
    }

    @Test
    void malformedImportSourceIsRejectedAndNothingIsStored() throws Exception {
        List<LayoutDtos.ImportSource> bad = List.of(
                new LayoutDtos.ImportSource("DXF", "plan.svg", SHA, 1, 1),
                new LayoutDtos.ImportSource("PDF", "plan.pdf", SHA, 1, 1),
                new LayoutDtos.ImportSource(null, "plan.svg", SHA, 1, 1),
                new LayoutDtos.ImportSource("SVG", "x".repeat(151), SHA, 1, 1),
                new LayoutDtos.ImportSource("SVG", "", SHA, 1, 1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", "ABC", 1, 1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", SHA.toUpperCase(), 1, 1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, -1, 1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, 1, -1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, null, 1),
                new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, 5, 6));
        for (LayoutDtos.ImportSource candidate : bad) {
            assertThrows(BadRequestException.class, () -> service.saveLayoutVersion(storeId, request(false, candidate)), String.valueOf(candidate));
        }
        assertTrue(versions.isEmpty());
        // the accepted kinds
        assertEquals("DRAFT", service.saveLayoutVersion(storeId, request(false, new LayoutDtos.ImportSource("RASTER_TRACE", "foto.png", SHA, 3, 3))).status());
    }

    @Test
    void beanValidationRejectsMalformedSourcesBeforeTheService() throws Exception {
        Validator validator = Validation.buildDefaultValidatorFactory().getValidator();
        assertTrue(validator.validate(request(false, source())).isEmpty());
        assertFalse(validator.validate(request(false, new LayoutDtos.ImportSource("SVG", "plan.svg", "zz", 1, 1))).isEmpty());
        assertFalse(validator.validate(request(false, new LayoutDtos.ImportSource("SVG", "x".repeat(151), SHA, 1, 1))).isEmpty());
        assertFalse(validator.validate(request(false, new LayoutDtos.ImportSource("SVG", "plan.svg", SHA, -1, 1))).isEmpty());
        assertFalse(validator.validate(request(false, new LayoutDtos.ImportSource("PDF", "plan.pdf", SHA, 1, 1))).isEmpty());
    }

    @Test
    void requestJsonWithImportSourceDeserializes() throws Exception {
        String json = "{\"layoutName\":\"x\",\"activate\":false,\"layout\":{\"shopName\":\"a\"},\"importSource\":{\"kind\":\"SVG\",\"fileName\":\"p.svg\",\"sha256\":\"" + SHA + "\",\"proposalCount\":4,\"acceptedCount\":3}}";
        LayoutDtos.LayoutSaveRequest parsed = mapper.readValue(json, LayoutDtos.LayoutSaveRequest.class);
        assertEquals("SVG", parsed.importSource().kind());
        assertEquals(3, parsed.importSource().acceptedCount());
        assertNull(mapper.readValue("{\"layout\":{}}", LayoutDtos.LayoutSaveRequest.class).importSource());
    }
}
