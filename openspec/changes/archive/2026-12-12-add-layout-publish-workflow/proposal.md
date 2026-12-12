## Why

The idea of this row was "draft and published layout, publish action, rollback to a published version; app reads only published". Verified against the code and the other changes, the workflow itself already exists; only its record and its safety are missing.

- **Draft, published and archived already exist.** `LayoutVersionStatus` has `DRAFT`, `ACTIVE`, `ARCHIVED` (`backend/indooro_server/src/main/java/at/htl/admin/entity/LayoutVersionStatus.java`), with a partial unique index of one ACTIVE row per store. The editor saves with `activate: false` (`admin-ui/src/EditorRoute.tsx`), `POST /api/stores/{storeId}/layout/versions/{layoutId}/activate` is the publish action (`StoreLayoutAdminService.activateLayoutVersion`, runs four validators), and activating an ARCHIVED version is the rollback (the editor labels it "Version wieder aktivieren"). The app reads only ACTIVE: `MobileStoreService.getCurrentLayoutWithEtag` uses `findActiveByStoreId`, the ETag is `LayoutEtag.ofActiveLayout(id, activatedAt)`. The "draft/published split" of this row is therefore done. Not repeated here.
- **Overlap with other changes, checked.** `add-store-release-gate` (V20, `stores.released`) is the customer visibility of a whole store, not layout versions. `add-staged-store-readiness` (EP-16) owns `baseVersionId` on SAVE, the readiness stages and the store release override. `add-layout-save-concurrency-and-history` (EP-20) owns the history summary fields, restore-as-new-draft and the compare summary, and states "publish workflow and draft/published separation (EP-52)" as out of its scope. `add-layout-reachability-validation` (EP-12, merged) already returns a non-blocking `reachability` field on the activate response (`withReachability`). None of them records a publication.
- **The real gaps** (audit `docs/engineering/audit/03-backend-and-digitalization.md`, layout version section: "activation is the gate", every activation is the same audit action):
  1. **No publication record.** `layout_versions.activated_at` is overwritten on every re-activation, so the time a version first went live is lost. The audit entry for a publish, a rollback and a save with `activate=true` is the same `ACTIVATE`. Nobody can see who replaced which version, when, or why. There is no note field on activation.
  2. **Stale publish is silent.** Two editors can both hold the same ACTIVE version in the editor; the second publish archives the first one's work without a hint. EP-16's `baseVersionId` protects SAVE only; `activateLayoutVersion` takes no precondition.
  3. **Re-activating the ACTIVE version is not a no-op.** `activateLayoutVersion` sets `activatedAt = now()` even when the version is already ACTIVE, which changes the mobile ETag (`LayoutEtag.ofActiveLayout`) and makes every app refetch an unchanged layout, and writes a misleading audit entry.

## What Changes

- Flyway migration (next free number at merge time, latest is V20): additive table `layout_publications`, append only: store, layout version, previous ACTIVE version (nullable), kind `PUBLISH` or `ROLLBACK`, note, actor role and label, time. No change to `layout_versions`, no backfill (history starts at deployment).
- `activateLayoutVersion` accepts an OPTIONAL body `LayoutPublishRequest { note (max 500), expectedActiveLayoutId }`. No body behaves as today. A present `expectedActiveLayoutId` that differs from the store's current ACTIVE version answers 409 `PUBLISH_BASE_CONFLICT` before anything is written. Each real activation writes one publication row: `ROLLBACK` when the target was ARCHIVED, else `PUBLISH`. `saveLayoutVersion` with an effective activation (including the legacy first save) writes a `PUBLISH` row too.
- Activating the version that is already ACTIVE is a no-op: 200 with the unchanged version, no row, no audit entry, `activatedAt` and the mobile ETag unchanged.
- New `GET /api/stores/{storeId}/layout/publications` (operationId `listStoreLayoutPublications`, same roles and store scope as the version list): newest first, optional `limit` (default 50, max 200).
- Audit: the existing action name `ACTIVATE` stays (consumers unchanged); the summary text names publish or rollback and the row id is the layout id as today.
- Admin UI (`EditorRoute.tsx` only, no change to `LayoutEditor.tsx`): optional note field for the publish and rollback actions, the publish call sends `expectedActiveLayoutId` from the loaded editor context, a 409 shows a German hint to reload, and a panel "Veröffentlichungen" lists the publication history (time, version, kind label, actor, note, replaced version).
- A regression test pins "app reads only published": saving or restoring a DRAFT changes neither the mobile layout response nor its ETag.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: ADDED requirements for the publication record, the publish precondition, the no-op rule and the history list. No existing requirement text is changed. (The existing requirement "Editor supports version save, publish, and preview" describes the editor buttons and stays valid.)

## Impact

- Backend: new `admin/entity/LayoutPublicationEntity.java`, `admin/repository/LayoutPublicationRepository.java`, `admin/dto/LayoutDtos.java` (`LayoutPublishRequest`, `LayoutPublicationResponse`), `admin/service/StoreLayoutAdminService.java` (`activateLayoutVersion`, `saveLayoutVersion`, new `listPublications`), `resource/admin/StoreLayoutAdminResource.java`, migration `backend/indooro_server/src/main/resources/db/migration/V<next>__layout_publications.sql`.
- Contract: `openspec/specs/shared-api/openapi.yaml` (optional body on `activateStoreLayoutVersion`, new path, two schemas), generated types via `npm run contract:types`. Contract file: one change at a time.
- Admin UI: `src/EditorRoute.tsx`, new `src/editor/publications.ts` (+ test), Playwright `tests/browser/editor-route.spec.ts`.
- Dependencies by EP id: none hard. Soft: EP-48 `add-admin-audit-log` (it adds an `AuditScope` overload to `AuditLogService.log`; this change keeps the action `ACTIVATE` and its entity type `LAYOUT`, which EP-48's filters and store history already name, and uses the scope overload when it is merged), EP-20 (also edits `EditorRoute.tsx`, `LayoutDtos.java`, `StoreLayoutAdminService.java`, `openapi.yaml`; its restore creates DRAFTs, which publish then activates, no conflict in meaning), EP-16 (`baseVersionId` for save; this change's `expectedActiveLayoutId` is a separate field on a separate endpoint; EP-16's release override for the whole store is a different action), EP-12 (the `reachability` field on the activate response exists; keep it), EP-13. Lane `layout`: take it after the changes that touch the same files merged, or rebase. Shared files that can conflict: `LayoutDtos.java`, `StoreLayoutAdminService.java`, `StoreLayoutAdminResource.java`, `openapi.yaml`, `EditorRoute.tsx`, the Flyway folder (TD-7).
- Cloud class 1 (JUnit with mocks as in `StoreLayoutDraftLifecycleTest`, `node --test`, Playwright; the migration is checked by the existing Flyway dev-services run in `./mvnw verify`).
- NOT in this change: a second approval step or a role split between "may save" and "may publish" (open question 1, needs a team decision about the store-manager role), scheduled publishing, `baseVersionId` on save (EP-16), restore-as-draft and compare (EP-20), the store `released` switch and readiness stages (EP-16, `add-store-release-gate`), mobile or iOS changes, retention of versions or publications, publication of the legacy global layout (`/api/layout`).
