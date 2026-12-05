## Context

Verified state of the code:

- `layout_versions` (`LayoutVersionEntity`): `versionNo`, `layoutName`, `layoutJson` (jsonb), `status` (DRAFT, ACTIVE, ARCHIVED), `changeNote`, `createdByRole`, `createdByLabel`, `activatedAt`, `createdAt`; unique `(store_id, version_no)`, partial unique index for one ACTIVE row per store.
- `StoreLayoutAdminService.saveLayoutVersion` always inserts a new row (`nextVersionNo`), under `storeAdminService.lockStore(storeId)`; actor from `auditLogService.currentActor()`; audit `LAYOUT`/`CREATE|ACTIVATE`.
- `listLayoutVersions` maps entities with `toVersionSummary(layoutId, versionNo, layoutName, status, createdAt, activatedAt)`; `getLayoutVersion` returns the full `StoreLayoutResponse`.
- `activateLayoutVersion` accepts any version of the store (including ARCHIVED) after the four validators; this is the live rollback and stays unchanged.
- Editor route: `EditorRoute.tsx` loads `/editor-context`, optional `?layoutId=` version, the list `GET .../versions`, saves with `activate: false` and the fixed note "Im neuen Layout-Editor als Entwurf gespeichert".
- EP-16 (`add-staged-store-readiness`) adds `baseVersionId` to `LayoutSaveRequest` and defines the editable version as "newest DRAFT newer than ACTIVE, else ACTIVE". Restore interacts with that definition only through the new draft it creates.

## Goals / Non-Goals

**Goals:**
- Make versions distinguishable (who, when, why, how big).
- Start a new draft from any older version in one action, non-destructively.
- Show a cheap, deterministic summary of the difference before restoring.

**Non-Goals:**
- Optimistic concurrency on save (EP-16).
- Draft/published separation (EP-52), retention, deletion of versions.
- A structured "restored from" column.

## Decisions

### 1. Narrow the idea; do not duplicate EP-16

Alternative: put `baseVersionId` here and remove it from EP-16. Rejected: EP-16 is specified, reviewed and sized around it (tasks 1.5, 4.3, 5.5, spec requirement with four scenarios). Moving it would edit another change. Boundary: this change does not touch `saveLayoutVersion`'s signature or the save request.

### 2. Restore is a copy into a new DRAFT, never an in-place change

`POST .../versions/{layoutId}/restore`, body optional `{ "changeNote": string|null }` (max 1500 characters so the combined note stays within 2000).

Algorithm in `StoreLayoutAdminService.restoreLayoutVersion(storeId, layoutId, request)` (`@Transactional`):
1. `adminAccessService.requireStoreAccess(storeId)`; reject a `changeNote` longer than 1500 characters with `BadRequestException` (also `@Size(max = 1500)` on the DTO for the HTTP path); `storeAdminService.lockStore(storeId)`.
2. `findByStoreAndId(storeId, layoutId)` else `NotFoundException("Layout-Version nicht gefunden.")` (same message as `getLayoutVersion`; a version of another store is also 404, no information leak).
3. `layoutDocumentValidator.validate(source.layoutJson)`: a stored document that no longer passes the current basic validation answers 400 with the validator's message, nothing written. Activation validators are NOT run (it is a draft, as for save with `activate=false`).
4. New entity: `store`, `versionNo = nextVersionNo`, `layoutName = source.layoutName`, `layoutJson = source.layoutJson.deepCopy()`, `status = DRAFT`, `changeNote = "Wiederhergestellt aus Version " + source.versionNo` + (`": " + note` when given), actor from `currentActor()`, `activatedAt = null`. `normalizeLayout` is reused so `shopName`/`exportDate` stay present.
5. `auditLogService.log("LAYOUT", newId, "RESTORE", "Layout-Version wiederhergestellt", null, response)`.

Alternatives: (a) re-activate the old row (exists already, changes the live layout, loses the "review first" step); (b) mutate the newest draft in place (destroys the draft someone may be editing, and the table is append-only by design, see audit section 1); (c) store `restoredFromVersionId` in a new column (needs migration and EP-14/15/16 migration ordering; the version number in the note plus the audit entry carry the same information). Decision: copy, no migration.

Naming: the existing editor and tests use "Wiederherstellen" for activating an ARCHIVED version unchanged (`archived store version can be restored unchanged from its direct link`). That stays the live rollback. This change adds "Als Entwurf wiederherstellen" (copy to a new DRAFT); labels and the spec keep the two apart. Response `Location` is `.../versions/{newId}`, not the restore path.

### 3. Summary fields

`LayoutVersionSummary(layoutId, versionNo, layoutName, status, createdAt, activatedAt, changeNote, createdByLabel, createdByRole, elementCount)`; `elementCount = layoutJson.path("elements").size()`. The entities (with jsonb) are already loaded by `listByStoreId`; no extra query. All new fields nullable in the contract (`type: [string, "null"]`, `[integer, "null"]`), old clients ignore them. Record gets a 6-argument secondary constructor so existing call sites and tests compile.

### 4. Diff summary (client only)

`summarizeLayoutDiff(a: LayoutDocument, b: LayoutDocument)` in `admin-ui/src/editor/versionDiff.ts` returns `{ added: string[], removed: string[], changed: string[], gridChanged: boolean }` where ids are `String(element.id)`. Elements are matched by `id`; "changed" means the canonical JSON (keys sorted recursively) differs. Elements without an id are counted by canonical JSON multiset (added/removed only). Deterministic, O(n log n), no dependency. Shown as text ("+3 hinzugefügt, −1 entfernt, 2 geändert"), the first 20 ids listed. Comparison base is the ACTIVE version (or the editable draft when no active version exists); the user may also pick any other version in the list as base (open question 2).

### 5. Editor history panel

In `EditorRoute.tsx` the existing `<section className="notice version-history">` keeps its position and loading/error behaviour (`versionError`, retry). Each row: `v{n} · {name} · {status label} · {createdByLabel} · {date de-AT} · {elementCount} Elemente`, change note on a second line, buttons "Öffnen" (existing link), "Als Entwurf wiederherstellen", "Vergleichen". Restore: `window.confirm` (the file already uses it for global publish in `LayoutEditor.tsx`): "Version {n} als neuen Entwurf wiederherstellen? Nicht gespeicherte Änderungen im Editor gehen verloren. Die aktive Version bleibt unverändert." On success the page navigates to `/admin/next/editor/?storeId=…&layoutId={new}` (same URL form as after save). Errors: `describeError` text in a `role="alert"` region, buttons stay enabled. During the request the buttons are `aria-disabled`.

### 6. Authorisation

Same class-level `@RolesAllowed({"admin","region-manager","store-manager"})` and `requireStoreAccess` as save. `StoreLayoutAdminResourceRoleTest` has a `STORE_CALLS` table of every endpoint; the new endpoint is added to it so the 403 matrix covers it.

## Data shapes

Request: `{ "changeNote": "optional, max 1500" }` or empty body. Response 201: `StoreLayoutResponse` with `status: "DRAFT"`, new `layoutId`, `versionNo = max+1`.
Error cases: 400 invalid stored document or note too long; 403 outside scope or wrong role; 404 unknown version or other store; 409 only from `lockStore` timeout (existing text "Filiallayout wird gerade bearbeitet. Bitte erneut versuchen.").

## Risks / Trade-offs

- Version table growth: each restore adds a row of the full JSON (store layouts are at most about 1000 x 1000 cells, in practice tens of KB). No retention in this change; open question 3.
- Restoring a version whose beacons are no longer assigned produces a draft that fails activation (`validateAssignedBeacons`) with the existing German message. Accepted: the draft is for editing; the editor already shows beacon warnings.
- Race with EP-16: after restore, another editor holding the previous editable version gets 409 on save (EP-16 rule). Intended.
- Unsaved editor changes are discarded on restore navigation; the confirm text says so.

## Migration

None. Old rows have `changeNote` possibly null: the panel shows "–".

## Open questions for the team

1. Should the history panel also offer restore for the ACTIVE version ("start a new draft from the live layout")? The design allows it; the UI offers it for every row.
2. Compare against ACTIVE only, or against any chosen version? Default here: ACTIVE, with a selector; the team may want the simple version.
3. Retention: how many versions per store are kept, and who may delete? Not decided here; no deletion endpoint is added.
4. Structured `restoredFromVersionNo` column instead of the change note convention (needs a Flyway migration, number taken at merge time).
