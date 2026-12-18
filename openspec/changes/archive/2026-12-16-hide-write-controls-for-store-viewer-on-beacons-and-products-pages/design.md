## Context

The backend decides; the UI only avoids showing buttons that end in 403. `admin-ui/src/routes.ts` already has the capability helpers (`canWrite`, `canManageStore`, `canManageOffers`), `StoreDetailPage.tsx` hides unusable controls (omits them, no disabled buttons), and EP-85 opens the editor read-only for the viewer. EP-55 (a11y) asks that every visible control works; a hidden control cannot fail, a disabled one needs an explanation for screen readers, so the existing "omit" pattern is also the simpler accessible one.

### Role matrix (verified in the code on origin/eng/integration)

Source of truth: `BeaconAdminResource` (`@RolesAllowed` per method), `BeaconAdminService` (`requireWrite`, `requireStoreManagement`, `requireAdmin`, `requireBeaconAccess`), `AdminProductResource`, `AdminProductAvailabilityResource`, `CatalogImportSessionResource`, `BelegplanImportResource`, `AdminRole.canWrite/canManageStore`, and `StoreStaffRoleMatrixTest`.

| Action | Endpoint (backend rule) | admin | region-manager | store-manager | store-editor | store-viewer | UI today | UI after |
|---|---|---|---|---|---|---|---|---|
| List/read beacons, products | GET (all five roles) | yes | yes | yes | yes | yes | yes | yes |
| Create beacon, bulk create | `POST /api/beacons`, `/bulk` (`admin`) | yes | no | no | no | no | admin only | unchanged |
| Edit beacon | `PUT /api/beacons/{id}` (admin, rm, sm, se) + `requireWrite` | yes | own region | own store | own store | no | all store roles | `canManageBeacon` with `canWrite` |
| Assign / move beacon, select rows | `POST .../assign` (admin, rm, sm, se), target store inside scope | yes | region stores | own store | own store | no | viewer shown | `assignableStores` empty for viewer |
| Assign a free (unassigned) beacon | `POST .../assign` (admin, rm, sm, se); `requireBeaconAccess(..., true)` lets every writing role assign a free beacon to a store inside its scope | yes | region stores | own store | own store | no | viewer shown | `canAssign` (`!currentStore`) needs non-empty `assignableStores`, so empty for viewer |
| Release beacon | `POST .../release` (admin, rm, sm, se); unassigned only admin | yes | region | own store | own store | no | viewer shown | via `canManageBeacon` |
| Archive beacon | `PATCH .../archive` (admin, rm, sm) + `requireStoreManagement`; unassigned only admin | yes | region | own store | no (403) | no | editor and viewer shown | `canArchiveBeacon` |
| Create/edit product | `POST /api/admin/products` (admin, rm, sm, se) | yes | yes | yes | yes | no | everyone | `productControls.edit` |
| Delete product | `DELETE /api/admin/products/{id}` (admin, rm, sm, se) | yes | yes | yes | yes | no | everyone | `productControls.edit` |
| Product availability | `POST /api/admin/products/availability` (admin, rm, sm) | yes | yes | yes | no (403) | no | everyone | `productControls.availability` |
| CSV and Belegplan import | `/api/stores/{id}/catalog/import-sessions...` (admin, rm, sm) | yes | yes | yes | no (403) | no | everyone | `productControls.importCatalog` |

Row "UI after": the UI hides the control exactly where the backend answers 403 for the role. Scope tests (own store, own region) stay as they are. Note (deviation from the EP-49 wording, also in `proposal.md`): the EP-49 text says an editor may "bulk import products"; that is `POST /api/admin/products/bulk`, which stays open for the editor in the backend and which the current UI never calls (verified by grep in `admin-ui/src`: only the unused runner and tests reference it; `/api/beacons/bulk` in `BeaconsPage.tsx` is the admin-only beacon bulk create) (the CSV and Belegplan panels use import sessions, manager roles only), so hiding the import panels for the editor matches what the UI actually sends.

## Goals / Non-Goals

Goals: every write control on `/beacons` and `/products` is shown if and only if the backend would accept it for the signed-in role; pure helpers carry the rules so unit tests cover the matrix; one browser test proves it end to end.

Non-Goals: backend changes; new roles; disabled-with-reason controls; other pages (offers use `canManageOffers` already); changing scope rules for region-manager.

## Decisions

1. **Hide, do not disable.** Alternative: disabled buttons with a title. Rejected: StoreDetailPage hides, EP-49 spec scenario says "shows no edit, archive or beacon assignment control", a disabled control needs an accessible reason (EP-55) and visual baselines would change for no gain.
2. **Gate inside the existing helpers.** `canManageBeacon` and `assignableStores` already feed every beacon control (`manageable`, `canAssign`, `selectable`, bulk bar), so two early returns remove all viewer controls without touching JSX. Alternative: gate each JSX spot; rejected (more places to miss).
3. **New `canArchiveBeacon`** instead of an inline `canManageStore` in JSX, so the archive rule is testable. `archiveBeacon` re-checks it like `releaseBeacon` re-checks `canManageBeacon` at `BeaconsPage.tsx:462/478`.
4. **`canImportCatalog` in `routes.ts`** next to `canManageOffers`, same role set; it is intentionally a separate name because the reason differs (import sessions and availability) and the two sets can diverge. Deny by default for unknown or missing role.
5. **`user` required in `ProductsPage`.** The optional type let a missing user act as "everything allowed" (`accessibleStores` returns all stores for `null`). `main.tsx` always passes it; a missing user now gets read-only controls.
6. **Backend stays the authority**: every scenario below still ends in 403 if the UI is bypassed; the UI helpers carry a doc comment saying so.

## Data shapes

`productControls(role: string | null | undefined): { edit: boolean; availability: boolean; importCatalog: boolean }` with `edit = canWrite(role)`, `availability = importCatalog = canImportCatalog(role)`.

## Error cases

- Role string unknown or missing: all three false; beacon helpers false/empty.
- Role downgraded while the page is open: the next `/api/admin/me` or 403 handling is unchanged; this change adds nothing.
- Editor opens a deep link with the availability dialog state: the dialog is only reachable from the hidden button, no URL state.

## Risks

- Another change (EP-14, EP-21, EP-44, EP-66, EP-82) edits the same JSX lines: conflicts are textual and small.
- The bundle gate: negligible growth (two small exported functions); measured in task 4.

## Open questions for the team

1. Should a read-only user see a one-line hint ("Nur Lesezugriff") instead of an empty "Aktionen" column? Not decided here; the store detail page shows none.
2. Should the backend let `store-editor` use the availability dialog and imports (the EP-49 text lists bulk import for the editor)? The UI follows the backend as it is.
