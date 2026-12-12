## Why

The idea of this row was "optimistic concurrency on layout save, version history with restore, conflict message in the editor". Verified against the code and the other changes, only part of it is still open:

- **Optimistic concurrency is already planned.** `add-staged-store-readiness` (EP-16, requirement "Layout saves detect concurrent edits with a base version", design decision on `LayoutSaveRequest.baseVersionId`) specifies the optional `baseVersionId`, the 409 `LAYOUT_BASE_CONFLICT`, the editor dialog (reload or "Als neuen Entwurf trotzdem speichern") and the findings `DRAFT_NEWER_THAN_ACTIVE` / `CONCURRENT_DRAFTS`. This change does NOT repeat it (rule: overlap narrows the idea). EP-16 is `blocked-team` (TD-2) only because of its stage and release workflow; the save-conflict part has no dependency on that decision, but it is not this change to pull it out.
- **A read-only history exists, restore does not.** `StoreLayoutAdminResource` has `GET /versions` (`listLayoutVersions`) and `GET /versions/{layoutId}`; `admin-ui/src/EditorRoute.tsx` renders the list ("Versionen", status label, "Öffnen"). `activateLayoutVersion` can re-activate an ARCHIVED version (rollback of the live layout), so the live rollback exists. Missing: (1) the list shows only `v{n} · name · status`, no author, time, change note or size, so nobody can tell versions apart (audit `docs/engineering/audit/03-backend-and-digitalization.md` section on layout versions: every save is a new row, no in-place draft; `changeNote` is always the same fixed text from the editor); (2) there is no way to start a new draft from an older version without opening it and saving again, which in the editor also resets the author and note; (3) no way to see what differs between two versions before restoring; (4) no retention or size statement for the unbounded version table (audit line "No retention/prune for store versions").
- `StoreLayoutAdminService.lockStore` already serialises saves per store (pessimistic lock, 409 on lock timeout). That protects numbering, not the user's intent; EP-16 covers the intent.

## What Changes

- Backend: `LayoutVersionSummary` gets `changeNote`, `createdByLabel`, `createdByRole` and `elementCount` (additive, nullable); `GET /versions` returns them.
- Backend: new `POST /api/stores/{storeId}/layout/versions/{layoutId}/restore` (operationId `restoreStoreLayoutVersion`, same roles and store scope as save). It copies the stored layout of any version of the store (DRAFT, ACTIVE or ARCHIVED) into a NEW version with status DRAFT, next version number, change note `Wiederhergestellt aus Version N` (plus an optional user note), audit action `RESTORE`. It never changes an existing row and never changes the active version. Response 201 with the new `StoreLayoutResponse` and a `Location` header.
- Admin UI: the "Versionen" section of the editor route becomes a history panel: author, time, change note, element count, status; actions "Öffnen", "Als Entwurf wiederherstellen" (with confirmation, opens the new draft in the editor), "Mit aktiver Version vergleichen" (summary: elements added, removed, changed by id, grid size change). The diff is a pure client function over two `GET /versions/{id}` responses.
- The editor save call sends a meaningful `changeNote` only if EP-16 or a later change adds an input; not part of this change.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: ADDED requirements for the history summary fields, the restore operation, and the history panel. No existing requirement text is changed.

## Impact

- Backend: `admin/dto/LayoutDtos.java` (`LayoutVersionSummary`, new `LayoutRestoreRequest`), `admin/service/StoreLayoutAdminService.java` (`toVersionSummary`, new `restoreLayoutVersion`), `resource/admin/StoreLayoutAdminResource.java`. No migration, no new table or column.
- Contract: `openspec/specs/shared-api/openapi.yaml` (`LayoutVersionSummary`, new path `/api/stores/{storeId}/layout/versions/{layoutId}/restore`, schema `LayoutRestoreRequest`), generated types `admin-ui/src/api/generated/schema.d.ts` and backend static `api.d.ts` via `npm run contract:types`. Contract file: one change at a time.
- Admin UI: `src/EditorRoute.tsx`, new `src/editor/versionDiff.ts` and `src/editor/versionDiff.test.ts`, Playwright `tests/browser/editor-route.spec.ts`.
- Dependencies by EP id: none hard. Soft: EP-16 (owns `baseVersionId` and the save-conflict dialog; a restored draft becomes the editable version the 409 rule compares against, which is intended), EP-13 (also edits `LayoutDtos`, `StoreLayoutAdminService`, the OpenAPI `LayoutSaveRequest`, `EditorRoute`/`LayoutEditor` area). Lane `layout`: take it after EP-12, EP-13, EP-16 or rebase on whichever merged first. Shared files that can conflict: `LayoutDtos.java`, `StoreLayoutAdminService.java`, `openapi.yaml`, `EditorRoute.tsx`.
- Cloud class 1 (JUnit with mocks as in `StoreLayoutDraftLifecycleTest`, `node --test`, Playwright).
- NOT in this change: `baseVersionId`, 409 on save, conflict dialog, new readiness findings (all EP-16); publish workflow and draft/published separation (EP-52); retention or pruning of versions; changing what activation validates; restore of the legacy global layout (`/api/layout/versions`, OpenSearch); a stored `restoredFrom` column; diff of element positions on the canvas.
