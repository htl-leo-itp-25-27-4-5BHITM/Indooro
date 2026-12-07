package at.htl.admin.service;

import at.htl.admin.dto.LayoutDtos;
import at.htl.admin.dto.MobileDtos;
import at.htl.admin.entity.LayoutPublicationEntity;
import at.htl.admin.entity.LayoutVersionEntity;
import at.htl.admin.entity.BeaconAssignmentEntity;
import at.htl.admin.entity.BeaconEntity;
import at.htl.admin.entity.LayoutVersionStatus;
import at.htl.admin.entity.RecordStatus;
import at.htl.admin.entity.StoreEntity;
import at.htl.admin.repository.LayoutPublicationRepository;
import at.htl.admin.repository.LayoutVersionRepository;
import at.htl.admin.repository.BeaconAssignmentRepository;
import at.htl.admin.repository.StoreRepository;
import at.htl.service.DefaultLayoutProvider;
import at.htl.service.LayoutDocumentValidator;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.ws.rs.BadRequestException;
import jakarta.ws.rs.WebApplicationException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.never;

class StoreLayoutDraftLifecycleTest {

    private final UUID storeId = UUID.fromString("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa");
    private final ObjectMapper mapper = new ObjectMapper();
    private final List<LayoutVersionEntity> versions = new ArrayList<>();

    private StoreLayoutAdminService adminService;
    private MobileStoreService mobileService;
    private StoreEntity store;
    private StoreAdminService storeAdminService;
    private final List<LayoutPublicationEntity> publications = new ArrayList<>();

    @BeforeEach
    void setUp() {
        store = new StoreEntity();
        store.id = storeId;
        store.name = "Testmarkt";
        store.status = RecordStatus.ACTIVE;

        LayoutVersionRepository versionsRepository = mock(LayoutVersionRepository.class);
        when(versionsRepository.findActiveByStoreId(storeId))
                .thenAnswer(call -> versions.stream().filter(v -> v.status == LayoutVersionStatus.ACTIVE).findFirst());
        when(versionsRepository.findByStoreAndId(eq(storeId), any(UUID.class)))
                .thenAnswer(call -> versions.stream()
                        .filter(v -> v.id.equals(call.getArgument(1, UUID.class))).findFirst());
        when(versionsRepository.listByStoreId(storeId))
                .thenAnswer(call -> versions.stream()
                        .sorted(Comparator.comparingInt((LayoutVersionEntity v) -> v.versionNo).reversed()).toList());
        when(versionsRepository.nextVersionNo(storeId))
                .thenAnswer(call -> versions.stream().mapToInt(v -> v.versionNo).max().orElse(0) + 1);
        doAnswer(call -> {
            LayoutVersionEntity version = call.getArgument(0, LayoutVersionEntity.class);
            version.id = UUID.randomUUID();
            version.createdAt = Instant.now();
            versions.add(version);
            return null;
        }).when(versionsRepository).persist(any(LayoutVersionEntity.class));

        LayoutPublicationRepository publicationRepository = mock(LayoutPublicationRepository.class);
        doAnswer(call -> {
            LayoutPublicationEntity record = call.getArgument(0, LayoutPublicationEntity.class);
            record.id = UUID.randomUUID();
            publications.add(record);
            return null;
        }).when(publicationRepository).persist(any(LayoutPublicationEntity.class));
        when(publicationRepository.listByStore(eq(storeId), org.mockito.ArgumentMatchers.anyInt()))
                .thenAnswer(call -> {
                    List<LayoutPublicationEntity> newestFirst = new ArrayList<>(publications);
                    java.util.Collections.reverse(newestFirst);
                    return newestFirst.stream().limit(call.getArgument(1, Integer.class)).toList();
                });
        when(publicationRepository.latestByStore(storeId))
                .thenAnswer(call -> publications.isEmpty() ? null : publications.get(publications.size() - 1));
        storeAdminService = mock(StoreAdminService.class);
        when(storeAdminService.requireStore(storeId)).thenReturn(store);
        when(storeAdminService.lockStore(storeId)).thenReturn(store);

        adminService = new StoreLayoutAdminService();
        adminService.layoutVersionRepository = versionsRepository;
        adminService.layoutPublicationRepository = publicationRepository;
        BeaconAssignmentRepository beaconAssignments = mock(BeaconAssignmentRepository.class);
        when(beaconAssignments.listActiveByStoreId(storeId)).thenReturn(List.of());
        adminService.beaconAssignmentRepository = beaconAssignments;
        adminService.storeAdminService = storeAdminService;
        adminService.adminAccessService = mock(AdminAccessService.class);
        AuditLogService audit = mock(AuditLogService.class);
        when(audit.currentActor()).thenReturn(AuditLogService.Actor.SYSTEM);
        adminService.auditLogService = audit;
        adminService.objectMapper = mapper;
        adminService.defaultLayoutProvider = new DefaultLayoutProvider(mapper);
        adminService.layoutDocumentValidator = new LayoutDocumentValidator();

        StoreRepository storesRepository = mock(StoreRepository.class);
        when(storesRepository.findByIdOptional(storeId)).thenReturn(Optional.of(store));
        mobileService = new MobileStoreService();
        mobileService.storeRepository = storesRepository;
        mobileService.layoutVersionRepository = versionsRepository;
        mobileService.defaultLayoutProvider = new DefaultLayoutProvider(mapper);
    }

    @Test
    void firstDraftIsRetrievableButMobileKeepsNoActiveFallbackUntilActivation() throws Exception {
        LayoutDtos.StoreLayoutResponse draft = adminService.saveLayoutVersion(storeId, request("Draft", false));

        assertEquals("DRAFT", draft.status());
        assertEquals(1, draft.versionNo());
        assertNull(draft.activatedAt());
        assertEquals(1, adminService.listLayoutVersions(storeId).size());
        assertEquals(draft.layout(), adminService.getLayoutVersion(storeId, draft.layoutId()).layout());
        assertEquals("DEFAULT", adminService.getCurrentLayout(storeId).status());
        assertEquals(draft.layoutId(), adminService.getEditorContext(storeId).currentLayout().layoutId());

        MobileDtos.MobileLayoutResponse beforePublish = mobileService.getCurrentLayout(storeId);
        assertEquals("DEFAULT", beforePublish.source());
        assertTrue(beforePublish.fallback());
        assertNull(beforePublish.layoutId());
        assertEquals("Testmarkt", beforePublish.layout().path("shopName").asText());

        LayoutDtos.StoreLayoutResponse published = adminService.activateLayoutVersion(storeId, draft.layoutId());
        assertEquals("ACTIVE", published.status());
        assertNotNull(published.activatedAt());

        MobileDtos.MobileLayoutResponse afterPublish = mobileService.getCurrentLayout(storeId);
        assertEquals("ACTIVE", afterPublish.source());
        assertFalse(afterPublish.fallback());
        assertEquals(draft.layoutId(), afterPublish.layoutId());
        assertEquals(draft.layout(), afterPublish.layout());
        assertEquals(1, activeCount());
        verify(storeAdminService, times(2)).lockStore(storeId);
    }

    @Test
    void savingDraftWithOneActiveVersionDoesNotChangeMobileUntilExplicitActivation() throws Exception {
        LayoutDtos.StoreLayoutResponse first = adminService.saveLayoutVersion(storeId, request("Published", true));
        LayoutDtos.StoreLayoutResponse second = adminService.saveLayoutVersion(storeId, request("Replacement", false));

        assertEquals("ACTIVE", first.status());
        assertEquals("DRAFT", second.status());
        assertEquals(2, second.versionNo());
        assertEquals(2, adminService.listLayoutVersions(storeId).size());
        assertEquals("DRAFT", adminService.getLayoutVersion(storeId, second.layoutId()).status());
        assertEquals(second.layoutId(), adminService.getEditorContext(storeId).currentLayout().layoutId());
        assertEquals(first.layoutId(), mobileService.getCurrentLayout(storeId).layoutId());
        assertEquals(1, activeCount());

        adminService.activateLayoutVersion(storeId, second.layoutId());

        assertEquals("ARCHIVED", adminService.getLayoutVersion(storeId, first.layoutId()).status());
        assertEquals("ACTIVE", adminService.getLayoutVersion(storeId, second.layoutId()).status());
        assertEquals(second.layoutId(), mobileService.getCurrentLayout(storeId).layoutId());
        assertEquals(second.layoutId(), adminService.getEditorContext(storeId).currentLayout().layoutId());
        assertEquals(1, activeCount());
    }

    @Test
    void editorDoesNotResumeAnOldDraftAfterNewerVersionWasPublished() throws Exception {
        adminService.saveLayoutVersion(storeId, request("Published first", true));
        adminService.saveLayoutVersion(storeId, request("Older draft", false));
        LayoutDtos.StoreLayoutResponse latest = adminService.saveLayoutVersion(storeId, request("Published later", true));

        assertEquals(latest.layoutId(), adminService.getEditorContext(storeId).currentLayout().layoutId());
        assertEquals(latest.layoutId(), mobileService.getCurrentLayout(storeId).layoutId());
    }

    @Test
    void explicitActivationOnFirstSaveRetainsExistingBehavior() throws Exception {
        LayoutDtos.StoreLayoutResponse first = adminService.saveLayoutVersion(storeId, request("Published", true));

        assertEquals("ACTIVE", first.status());
        assertEquals(first.layoutId(), mobileService.getCurrentLayout(storeId).layoutId());
        assertEquals(1, activeCount());
    }

    @Test
    void omittedActivationOnFirstSaveRetainsLegacyClientBehavior() throws Exception {
        LayoutDtos.LayoutSaveRequest draftRequest = request("Legacy client", false);
        LayoutDtos.StoreLayoutResponse first = adminService.saveLayoutVersion(storeId,
                new LayoutDtos.LayoutSaveRequest(draftRequest.layoutName(), draftRequest.changeNote(), null, draftRequest.layout()));

        assertEquals("ACTIVE", first.status());
        assertEquals(first.layoutId(), mobileService.getCurrentLayout(storeId).layoutId());
        assertEquals(1, activeCount());
    }

    @Test
    void legacyStringIdsRemainDraftsUntilRepairedBeforeActivation() throws Exception {
        JsonNode layout = mapper.readTree("{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":20,\"height\":20},\"elements\":[{\"id\":\"legacy-1\",\"type\":\"shelf\",\"x\":1,\"y\":1,\"width\":2,\"height\":2}]}");
        LayoutDtos.LayoutSaveRequest immediate = new LayoutDtos.LayoutSaveRequest("Old", "Test", true, layout);
        assertThrows(jakarta.ws.rs.WebApplicationException.class,
                () -> adminService.saveLayoutVersion(storeId, immediate));
        assertEquals(0, versions.size());

        LayoutDtos.StoreLayoutResponse draft = adminService.saveLayoutVersion(storeId,
                new LayoutDtos.LayoutSaveRequest("Old", "Test", false, layout));
        assertEquals("DRAFT", draft.status());
        assertThrows(jakarta.ws.rs.WebApplicationException.class,
                () -> adminService.activateLayoutVersion(storeId, draft.layoutId()));
        assertEquals("DRAFT", adminService.getLayoutVersion(storeId, draft.layoutId()).status());
        assertEquals(0, activeCount());
    }

    @Test
    void publishingRejectsAStoreBeaconWithoutAnActiveAssignment() throws Exception {
        JsonNode layout = mapper.readTree("{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":20,\"height\":20},\"elements\":[{\"id\":1,\"type\":\"beacon\",\"x\":5,\"y\":5,\"beaconId\":\"B-404\"}]}");
        LayoutDtos.LayoutSaveRequest immediate = new LayoutDtos.LayoutSaveRequest("Beacon", "Test", true, layout);
        assertThrows(BadRequestException.class, () -> adminService.saveLayoutVersion(storeId, immediate));
        assertEquals(0, versions.size());

        LayoutDtos.LayoutSaveRequest draftRequest = new LayoutDtos.LayoutSaveRequest("Beacon", "Test", false, layout);
        LayoutDtos.StoreLayoutResponse draft = adminService.saveLayoutVersion(storeId, draftRequest);
        assertThrows(BadRequestException.class, () -> adminService.activateLayoutVersion(storeId, draft.layoutId()));
        assertEquals("DRAFT", adminService.getLayoutVersion(storeId, draft.layoutId()).status());

        BeaconEntity beacon = new BeaconEntity();
        beacon.id = UUID.randomUUID();
        beacon.beaconCode = "B-404";
        BeaconAssignmentEntity assignment = new BeaconAssignmentEntity();
        assignment.beacon = beacon;
        when(adminService.beaconAssignmentRepository.listActiveByStoreId(storeId)).thenReturn(List.of(assignment));
        assertEquals("ACTIVE", adminService.activateLayoutVersion(storeId, draft.layoutId()).status());
    }

    private LayoutDtos.LayoutSaveRequest enclosedShelfRequest(boolean activate) throws Exception {
        JsonNode layout = mapper.readTree("{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":20,\"height\":20},\"elements\":["
                + "{\"id\":1,\"type\":\"entrance\",\"x\":9,\"y\":19,\"width\":2,\"height\":1},"
                + "{\"id\":2,\"type\":\"shelf\",\"category\":\"110/1\",\"x\":5,\"y\":5,\"width\":1,\"height\":1},"
                + "{\"id\":3,\"type\":\"wall\",\"x\":4,\"y\":5,\"width\":1,\"height\":1},"
                + "{\"id\":4,\"type\":\"wall\",\"x\":6,\"y\":5,\"width\":1,\"height\":1},"
                + "{\"id\":5,\"type\":\"wall\",\"x\":5,\"y\":4,\"width\":1,\"height\":1},"
                + "{\"id\":6,\"type\":\"wall\",\"x\":5,\"y\":6,\"width\":1,\"height\":1}]}");
        return new LayoutDtos.LayoutSaveRequest("Enclosed", "test", activate, layout);
    }

    @Test
    void draftWithEnclosedShelfReturnsReachabilityFindingsAndIsStored() throws Exception {
        LayoutDtos.StoreLayoutResponse draft = adminService.saveLayoutVersion(storeId, enclosedShelfRequest(false));

        assertEquals("DRAFT", draft.status());
        assertEquals(1, versions.size());
        assertNotNull(draft.reachability());
        assertTrue(draft.reachability().computed());
        assertTrue(draft.reachability().findings().stream()
                .anyMatch(f -> "SHELF_UNREACHABLE".equals(f.code()) && "2".equals(f.elementId())));
        assertNull(adminService.getLayoutVersion(storeId, draft.layoutId()).reachability());
    }

    @Test
    void activationWithEnclosedShelfSucceedsAndCarriesFindings() throws Exception {
        LayoutDtos.StoreLayoutResponse draft = adminService.saveLayoutVersion(storeId, enclosedShelfRequest(false));
        LayoutDtos.StoreLayoutResponse active = adminService.activateLayoutVersion(storeId, draft.layoutId());

        assertEquals("ACTIVE", active.status());
        assertTrue(active.reachability().findings().stream().anyMatch(f -> "SHELF_UNREACHABLE".equals(f.code())));
        assertNull(adminService.getCurrentLayout(storeId).reachability());
    }

    private LayoutVersionEntity seedVersion(int versionNo, LayoutVersionStatus status, String json, String note) throws Exception {
        LayoutVersionEntity v = new LayoutVersionEntity();
        v.id = UUID.randomUUID();
        v.store = store;
        v.versionNo = versionNo;
        v.layoutName = "Version " + versionNo;
        v.layoutJson = mapper.readTree(json);
        v.status = status;
        v.changeNote = note;
        v.createdByLabel = "Max Muster";
        v.createdByRole = "store-manager";
        v.createdAt = Instant.now();
        versions.add(v);
        return v;
    }

    private static final String DOC_ONE = "{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":40,\"height\":60},\"elements\":[{\"id\":1,\"type\":\"shelf\",\"x\":1,\"y\":2,\"width\":3,\"height\":4}],\"exportDate\":\"2026-10-11\"}";

    @Test
    void restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched() throws Exception {
        LayoutVersionEntity archived = seedVersion(2, LayoutVersionStatus.ARCHIVED, DOC_ONE, "alt");
        LayoutVersionEntity active = seedVersion(5, LayoutVersionStatus.ACTIVE, "{\"shopName\":\"X\",\"gridSize\":{\"width\":9,\"height\":9},\"elements\":[]}", "live");

        LayoutDtos.StoreLayoutResponse restored = adminService.restoreLayoutVersion(storeId, archived.id, null);

        assertEquals("DRAFT", restored.status());
        assertEquals(6, restored.versionNo());
        assertNull(restored.activatedAt());
        assertEquals(archived.layoutJson, restored.layout());
        LayoutVersionEntity created = versions.stream().filter(v -> v.id.equals(restored.layoutId())).findFirst().orElseThrow();
        assertEquals("Version 2", created.layoutName);
        assertEquals("Wiederhergestellt aus Version 2", created.changeNote);
        assertEquals(LayoutVersionStatus.ACTIVE, active.status);
        assertEquals(LayoutVersionStatus.ARCHIVED, archived.status);
        assertEquals("alt", archived.changeNote);
        assertEquals(1, activeCount());
        verify(storeAdminService).lockStore(storeId);
        verify(adminService.auditLogService).log(any(AuditScope.class), eq("LAYOUT"), eq(restored.layoutId()), eq("RESTORE"), any(), any(), any());
    }

    @Test
    void restoreCopiesTheDocumentInsteadOfSharingIt() throws Exception {
        LayoutVersionEntity source = seedVersion(1, LayoutVersionStatus.ARCHIVED, DOC_ONE, null);
        LayoutDtos.StoreLayoutResponse restored = adminService.restoreLayoutVersion(storeId, source.id, null);
        assertEquals(source.layoutJson, restored.layout());
        org.junit.jupiter.api.Assertions.assertNotSame(source.layoutJson, restored.layout());
    }

    @Test
    void restoreWithNoteAppendsIt() throws Exception {
        LayoutVersionEntity source = seedVersion(2, LayoutVersionStatus.ARCHIVED, DOC_ONE, null);
        adminService.restoreLayoutVersion(storeId, source.id, new LayoutDtos.LayoutRestoreRequest("Rückbau nach Umbau"));
        assertEquals("Wiederhergestellt aus Version 2: Rückbau nach Umbau", versions.get(1).changeNote);
    }

    @Test
    void restoreIgnoresABlankNote() throws Exception {
        LayoutVersionEntity source = seedVersion(2, LayoutVersionStatus.ARCHIVED, DOC_ONE, null);
        adminService.restoreLayoutVersion(storeId, source.id, new LayoutDtos.LayoutRestoreRequest("   "));
        assertEquals("Wiederhergestellt aus Version 2", versions.get(1).changeNote);
    }

    @Test
    void restoreAcceptsActiveAndDraftSources() throws Exception {
        LayoutVersionEntity active = seedVersion(1, LayoutVersionStatus.ACTIVE, DOC_ONE, null);
        LayoutVersionEntity draft = seedVersion(2, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        assertEquals(3, adminService.restoreLayoutVersion(storeId, active.id, null).versionNo());
        assertEquals(4, adminService.restoreLayoutVersion(storeId, draft.id, null).versionNo());
        assertEquals(1, activeCount());
        assertEquals(LayoutVersionStatus.ACTIVE, active.status);
    }

    @Test
    void restoreOfUnknownOrForeignVersionIsNotFound() throws Exception {
        assertThrows(jakarta.ws.rs.NotFoundException.class,
                () -> adminService.restoreLayoutVersion(storeId, UUID.randomUUID(), null));
        assertEquals(0, versions.size());
    }

    @Test
    void restoreOfInvalidStoredDocumentIsRejectedWithoutWriting() throws Exception {
        LayoutVersionEntity broken = seedVersion(1, LayoutVersionStatus.ARCHIVED, "{\"shopName\":\"X\"}", null);
        jakarta.ws.rs.WebApplicationException ex = assertThrows(jakarta.ws.rs.WebApplicationException.class,
                () -> adminService.restoreLayoutVersion(storeId, broken.id, null));
        assertEquals(400, ex.getResponse().getStatus());
        verify(adminService.layoutVersionRepository, org.mockito.Mockito.never()).persist(any(LayoutVersionEntity.class));
        assertEquals(1, versions.size());
    }

    @Test
    void restoreRejectsANoteOfMoreThan1500Characters() throws Exception {
        LayoutVersionEntity source = seedVersion(1, LayoutVersionStatus.ARCHIVED, DOC_ONE, null);
        assertThrows(BadRequestException.class, () -> adminService.restoreLayoutVersion(storeId, source.id,
                new LayoutDtos.LayoutRestoreRequest("x".repeat(1501))));
        adminService.restoreLayoutVersion(storeId, source.id, new LayoutDtos.LayoutRestoreRequest("x".repeat(1500)));
        assertEquals(2, versions.size());
    }

    @Test
    void versionListCarriesAuthorNoteAndElementCount() throws Exception {
        seedVersion(1, LayoutVersionStatus.ARCHIVED, "{\"shopName\":\"X\",\"gridSize\":{\"width\":9,\"height\":9}}", null);
        seedVersion(3, LayoutVersionStatus.DRAFT, "{\"shopName\":\"X\",\"gridSize\":{\"width\":9,\"height\":9},\"elements\":[{\"id\":1},{\"id\":2},{\"id\":3}]}", "Regal 4 verschoben");

        List<LayoutDtos.LayoutVersionSummary> list = adminService.listLayoutVersions(storeId);

        assertEquals(3, list.get(0).versionNo());
        assertEquals("Max Muster", list.get(0).createdByLabel());
        assertEquals("store-manager", list.get(0).createdByRole());
        assertEquals("Regal 4 verschoben", list.get(0).changeNote());
        assertEquals(3, list.get(0).elementCount());
        assertEquals(0, list.get(1).elementCount());
        assertNull(list.get(1).changeNote());
    }

    private long activeCount() {
        return versions.stream().filter(v -> v.status == LayoutVersionStatus.ACTIVE).count();
    }

    // ---- add-layout-publish-workflow ----

    private static final String DOC_EMPTY = "{\"shopName\":\"X\",\"gridSize\":{\"width\":9,\"height\":9},\"elements\":[]}";

    @Test
    void activatingADraftOverAnActiveVersionRecordsPublish() throws Exception {
        LayoutVersionEntity active = seedVersion(3, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        LayoutVersionEntity draft = seedVersion(4, LayoutVersionStatus.DRAFT, DOC_ONE, "neu");
        when(adminService.auditLogService.currentActor())
                .thenReturn(new AuditLogService.Actor("store-manager", "Max Muster", "sub"));

        adminService.activateLayoutVersion(storeId, draft.id, new LayoutDtos.LayoutPublishRequest("  Regal 7 verschoben ", active.id));

        assertEquals(1, publications.size());
        LayoutPublicationEntity record = publications.get(0);
        assertEquals("PUBLISH", record.kind);
        assertEquals(4, record.versionNo);
        assertEquals(draft.id, record.layout.id);
        assertEquals(active.id, record.previousLayoutId);
        assertEquals(3, record.previousVersionNo);
        assertEquals("Regal 7 verschoben", record.note);
        assertEquals("store-manager", record.publishedByRole);
        assertEquals("Max Muster", record.publishedByLabel);
        assertNotNull(record.publishedAt);
        assertEquals(LayoutVersionStatus.ARCHIVED, active.status);
        verify(adminService.auditLogService).log(any(AuditScope.class), eq("LAYOUT"), eq(draft.id), eq("ACTIVATE"),
                eq("Layout-Version veröffentlicht"), any(), any());
    }

    @Test
    void activatingAnArchivedVersionRecordsRollback() throws Exception {
        LayoutVersionEntity archived = seedVersion(3, LayoutVersionStatus.ARCHIVED, DOC_ONE, "alt");
        LayoutVersionEntity active = seedVersion(4, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");

        adminService.activateLayoutVersion(storeId, archived.id);

        assertEquals(1, publications.size());
        assertEquals("ROLLBACK", publications.get(0).kind);
        assertEquals(3, publications.get(0).versionNo);
        assertEquals(4, publications.get(0).previousVersionNo);
        assertNull(publications.get(0).note);
        assertEquals(LayoutVersionStatus.ARCHIVED, active.status);
        verify(adminService.auditLogService).log(any(AuditScope.class), eq("LAYOUT"), eq(archived.id), eq("ACTIVATE"),
                eq("Layout-Version zurückgerollt"), any(), any());
    }

    @Test
    void activationWithoutPreviousActiveRowHasNullPrevious() throws Exception {
        LayoutVersionEntity draft = seedVersion(1, LayoutVersionStatus.DRAFT, DOC_ONE, null);

        adminService.activateLayoutVersion(storeId, draft.id);

        assertEquals(1, publications.size());
        assertNull(publications.get(0).previousLayoutId);
        assertNull(publications.get(0).previousVersionNo);
    }

    @Test
    void saveWithActivationRecordsPublishWithChangeNoteAndDraftSaveRecordsNothing() throws Exception {
        LayoutVersionEntity active = seedVersion(2, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");

        adminService.saveLayoutVersion(storeId, request("Draft", false));
        assertEquals(0, publications.size());

        LayoutDtos.StoreLayoutResponse saved = adminService.saveLayoutVersion(storeId, request("Live", true));
        assertEquals(1, publications.size());
        LayoutPublicationEntity record = publications.get(0);
        assertEquals("PUBLISH", record.kind);
        assertEquals(saved.layoutId(), record.layout.id);
        assertEquals(2, record.previousVersionNo);
        assertEquals(active.id, record.previousLayoutId);
        assertEquals("Test", record.note);
    }

    @Test
    void legacyFirstSaveRecordsPublishWithoutPrevious() throws Exception {
        LayoutDtos.LayoutSaveRequest base = request("Legacy", false);
        adminService.saveLayoutVersion(storeId,
                new LayoutDtos.LayoutSaveRequest(base.layoutName(), base.changeNote(), null, base.layout()));
        assertEquals(1, publications.size());
        assertNull(publications.get(0).previousLayoutId);
    }

    @Test
    void validatorFailurePersistsNoRecord() throws Exception {
        LayoutVersionEntity active = seedVersion(1, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        LayoutVersionEntity bad = seedVersion(2, LayoutVersionStatus.DRAFT,
                "{\"shopName\":\"X\",\"gridSize\":{\"width\":20,\"height\":20},\"elements\":[{\"id\":1,\"type\":\"beacon\",\"x\":5,\"y\":5,\"beaconId\":\"B-404\"}]}", null);

        assertThrows(BadRequestException.class, () -> adminService.activateLayoutVersion(storeId, bad.id));

        assertEquals(0, publications.size());
        assertEquals(LayoutVersionStatus.ACTIVE, active.status);
    }

    @Test
    void activatingTheActiveVersionIsANoOp() throws Exception {
        LayoutVersionEntity active = seedVersion(1, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        Instant since = Instant.parse("2026-10-01T10:00:00Z");
        active.activatedAt = since;

        LayoutDtos.StoreLayoutResponse response = adminService.activateLayoutVersion(storeId, active.id,
                new LayoutDtos.LayoutPublishRequest("x", UUID.randomUUID()));

        assertEquals("ACTIVE", response.status());
        assertEquals(since, active.activatedAt);
        assertEquals(since, response.activatedAt());
        assertEquals(0, publications.size());
        verify(adminService.auditLogService, never()).log(any(), any(), any(), any(), any(), any());
    }

    @Test
    void mismatchingExpectedActiveIdAnswers409AndWritesNothing() throws Exception {
        LayoutVersionEntity active = seedVersion(3, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        LayoutVersionEntity draft = seedVersion(4, LayoutVersionStatus.DRAFT, DOC_ONE, null);

        WebApplicationException conflict = assertThrows(WebApplicationException.class, () ->
                adminService.activateLayoutVersion(storeId, draft.id,
                        new LayoutDtos.LayoutPublishRequest(null, UUID.randomUUID())));

        assertEquals(409, conflict.getResponse().getStatus());
        assertTrue(conflict.getMessage().startsWith("PUBLISH_BASE_CONFLICT:"));
        assertEquals(0, publications.size());
        assertEquals(LayoutVersionStatus.ACTIVE, active.status);
        assertEquals(LayoutVersionStatus.DRAFT, draft.status);
        verify(adminService.auditLogService, never()).log(any(), any(), any(), any(), any(), any());
    }

    @Test
    void matchingExpectedIdSucceedsAndStoreWithoutActiveRowConflictsOnAnyExpectedId() throws Exception {
        LayoutVersionEntity active = seedVersion(3, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        LayoutVersionEntity draft = seedVersion(4, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        adminService.activateLayoutVersion(storeId, draft.id, new LayoutDtos.LayoutPublishRequest(null, active.id));
        assertEquals(LayoutVersionStatus.ACTIVE, draft.status);

        versions.clear();
        LayoutVersionEntity lonely = seedVersion(1, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        WebApplicationException conflict = assertThrows(WebApplicationException.class, () ->
                adminService.activateLayoutVersion(storeId, lonely.id,
                        new LayoutDtos.LayoutPublishRequest(null, UUID.randomUUID())));
        assertEquals(409, conflict.getResponse().getStatus());
        assertTrue(conflict.getMessage().startsWith("PUBLISH_BASE_CONFLICT:"));
    }

    @Test
    void nullRequestAndNullFieldSkipThePreconditionAndLongNoteIsRejected() throws Exception {
        seedVersion(3, LayoutVersionStatus.ACTIVE, DOC_EMPTY, "live");
        LayoutVersionEntity a = seedVersion(4, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        adminService.activateLayoutVersion(storeId, a.id, new LayoutDtos.LayoutPublishRequest("ok", null));
        assertEquals(LayoutVersionStatus.ACTIVE, a.status);
        LayoutVersionEntity b = seedVersion(5, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        adminService.activateLayoutVersion(storeId, b.id, null);
        assertEquals(LayoutVersionStatus.ACTIVE, b.status);
        assertEquals(2, publications.size());

        LayoutVersionEntity c = seedVersion(6, LayoutVersionStatus.DRAFT, DOC_ONE, null);
        assertThrows(BadRequestException.class, () ->
                adminService.activateLayoutVersion(storeId, c.id, new LayoutDtos.LayoutPublishRequest("x".repeat(501), null)));
        assertEquals(2, publications.size());
        assertEquals(LayoutVersionStatus.DRAFT, c.status);
    }

    @Test
    void listPublicationsIsNewestFirstClampedAndEmptyForNewStores() throws Exception {
        assertTrue(adminService.listPublications(storeId, null).isEmpty());
        seedVersion(1, LayoutVersionStatus.ACTIVE, DOC_EMPTY, null);
        for (int i = 2; i <= 4; i++) {
            LayoutVersionEntity v = seedVersion(i, LayoutVersionStatus.DRAFT, DOC_ONE, null);
            adminService.activateLayoutVersion(storeId, v.id);
        }
        List<LayoutDtos.LayoutPublicationResponse> two = adminService.listPublications(storeId, 2);
        assertEquals(2, two.size());
        assertEquals(4, two.get(0).versionNo());
        assertEquals(3, two.get(1).versionNo());
        assertEquals(1, adminService.listPublications(storeId, 0).size());
        assertEquals(3, adminService.listPublications(storeId, 500).size());
        assertEquals(3, adminService.listPublications(storeId, null).size());
        assertEquals("PUBLISH", two.get(0).kind());
        assertEquals(3, two.get(0).previousVersionNo());
    }

    @Test
    void listPublicationsOfUnknownStoreIsNotFound() {
        UUID other = UUID.randomUUID();
        when(storeAdminService.requireStore(other)).thenThrow(new jakarta.ws.rs.NotFoundException("x"));
        assertThrows(jakarta.ws.rs.NotFoundException.class, () -> adminService.listPublications(other, null));
    }

    @Test
    void draftSaveAndNoOpActivationLeaveTheMobileLayoutUnchanged() throws Exception {
        LayoutDtos.StoreLayoutResponse first = adminService.saveLayoutVersion(storeId, request("Live", true));
        MobileDtos.MobileLayoutResponse before = mobileService.getCurrentLayout(storeId);
        String etagBefore = mobileService.getCurrentLayoutWithEtag(storeId).etag();

        adminService.saveLayoutVersion(storeId, request("Draft", false));
        adminService.activateLayoutVersion(storeId, first.layoutId());

        assertEquals(before, mobileService.getCurrentLayout(storeId));
        assertEquals(etagBefore, mobileService.getCurrentLayoutWithEtag(storeId).etag());
    }

    private LayoutDtos.LayoutSaveRequest request(String name, boolean activate) throws Exception {
        JsonNode layout = mapper.readTree("{\"shopName\":\"Testmarkt\",\"gridSize\":{\"width\":40,\"height\":60},\"elements\":[{\"id\":1,\"type\":\"shelf\",\"x\":1,\"y\":2,\"width\":3,\"height\":4}],\"exportDate\":\"2026-10-11\"}");
        return new LayoutDtos.LayoutSaveRequest(name, "Test", activate, layout);
    }
}
