## Why

`add-store-staff-roles` (EP-49) added `store-editor` and `store-viewer`. The backend enforces them; the admin UI gates only the store detail page (`StoreDetailPage.tsx:115-118`, `canWrite`/`canManageStore` from `admin-ui/src/routes.ts`) and the editor (EP-85). The beacon and product pages were not touched:

- `admin-ui/src/BeaconsPage.tsx:142-147` `canManageBeacon` returns true for every store-scoped role on its own store (`isStoreScoped(user.role)`), and `assignableStores` (`:153-155`) lists the own store for them. A `store-viewer` therefore sees "Bearbeiten", "Freigeben", "Archivieren", the row "Zuweisen an …" select, the row checkboxes and the bulk assign bar, and gets 403 only after clicking.
- A `store-editor` sees "Archivieren" although the backend answers 403 (`BeaconAdminResource.archiveBeacon` allows `admin`, `region-manager`, `store-manager`; the EP-49 requirement "Store editor maintains content but not the store itself" says so).
- `admin-ui/src/ProductsPage.tsx:206` takes `user?` only for `accessibleStores`; the header button "Produkt anlegen" (`:216`), the empty-state "Erstes Produkt anlegen", the row buttons "Bearbeiten", "Verfügbarkeit", "Löschen" (`:437`) and the CSV/Belegplan import tabs and panels (`:391-398`) are shown to everyone. The availability dialog and both import APIs are closed to `store-editor` as well (see the matrix).

Reproduced 2026-12-07 in a scratch copy (node:test with tsx against `BeaconsPage.tsx`, nothing committed): for a beacon assigned to store S1 and a user scoped to S1, `canManageBeacon` is `true` for `store-viewer`, `store-editor` and `store-manager`, and `assignableStores(...).length` is 1 for all three.

EP-153 (viewer pages) covers only StoreDetailPage and AccessAssignmentsPage; this change is the beacon and product half.

## What Changes

- `admin-ui/src/routes.ts`: one new pure helper `canImportCatalog(role)` (true for `admin`, `region-manager`, `store-manager`; deny by default), used for the catalogue import and the availability dialog, both closed to `store-editor` by the backend. `canWrite` and `canManageStore` stay as they are.
- `admin-ui/src/BeaconsPage.tsx`:
  - `canManageBeacon` returns false when `!canWrite(user.role)` (viewer, unknown, missing role) before any scope test.
  - `assignableStores` returns `[]` when `!canWrite(user.role)`.
  - New exported `canArchiveBeacon(user, beacon, stores)` = `canManageBeacon(...)` and `canManageStore(user.role)`; the "Archivieren" menu item uses it (and `archiveBeacon` guards with it).
  - "Beacon anlegen" and "Mehrere anlegen" stay `admin` only (unchanged, already matches `@RolesAllowed("admin")`).
- `admin-ui/src/ProductsPage.tsx`: `user` becomes a required prop (the only caller `main.tsx:111` already passes it). New exported pure `productControls(role)` returns `{ edit, availability, importCatalog }` from `canWrite` and `canImportCatalog`. Controls that the role cannot use are not rendered (the store detail pattern): "Produkt anlegen", "Erstes Produkt anlegen", "Bearbeiten", "Löschen" need `edit`; "Verfügbarkeit" and the whole import tablist and panel need `availability` / `importCatalog`. The product list, search, filters, paging and the read-only data stay for every role.
- Tests first: unit rows in `BeaconsPage.test.ts`, `ProductsPage.test.ts`, `routes.test.ts`; one Playwright spec `admin-ui/tests/browser/store-staff-roles-catalog-ui.spec.ts` (viewer, editor, manager, admin on both pages; proves no write request is sent).
- No backend change: the backend is the authority and already matches (matrix in design.md).
- **Deviation from the EP-49 text, stated here on purpose:** `add-store-staff-roles` lists "bulk import" of products among the `store-editor` rights. That right is the endpoint `POST /api/admin/products/bulk` (still `@RolesAllowed` for the editor, unchanged, verified 2026-12-07). The admin UI no longer calls it: `grep admin-ui/src` finds `BULK_PATH` only in `catalogImportRunner.ts` and `bulkRunnerDeps` only in `catalogCsvImport.ts` and tests, and neither is rendered; the CSV and Belegplan panels of `/products` create import sessions, which the backend closes to the editor (403). So the editor never could use the panels, and hiding them removes a 403 button, but it is not what the EP-49 sentence suggests to a reader. This change does not give the editor an import UI and does not change the backend; open question 2 in design.md asks the team whether it should.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-role-access-control`: one ADDED requirement (beacon and product pages show write controls per role). The EP-49 requirement "Admin UI reflects store staff roles" lives in the unarchived change `add-store-staff-roles`, so it cannot be MODIFIED here; this requirement complements it.

## Impact

- Files: `admin-ui/src/routes.ts`, `admin-ui/src/BeaconsPage.tsx`, `admin-ui/src/ProductsPage.tsx`, `admin-ui/src/routes.test.ts`, `admin-ui/src/BeaconsPage.test.ts`, `admin-ui/src/ProductsPage.test.ts`, new `admin-ui/tests/browser/store-staff-roles-catalog-ui.spec.ts`. About 150 changed lines.
- API: none. No OpenAPI, no generated types, no Flyway, no dependency.
- Dependencies by EP id: EP-49 (merged: roles, `canWrite`, `canManageStore`). Soft: EP-14 and EP-66 (also edit `BeaconsPage.tsx`), EP-21 and EP-44 (edit `ProductsPage.tsx`), EP-55 and EP-82 (a11y in the same JSX); all are line-local to this change, resolve at the JSX gates.
- Lane: `admin-ui`. `ProductsPage.tsx` is a file of lane `catalog` and `BeaconsPage.tsx` follows the layout lane (see `backlog.yaml` lane text): the edits are a few gated expressions, so the change waits only while a catalog or layout change that edits these two files is `in-progress`. Checked against `backlog.yaml` on 2026-12-07: no change that edits these files is `in-progress` (EP-55 and EP-66 are in `review`, EP-14 `blocked-team`, EP-21 and EP-44 merged, EP-82 `ready-after-deps`); recheck at pickup.
- Shared gates: admin-ui bundle gate (`admin-ui/scripts/bundle-budget.json`, EP-142/EP-147, decision D-14): the change adds a few dozen bytes to two existing route chunks, no new import, no new chunk; `npm run check:bundle` must stay green and the budgets are not changed. Visual baselines (`tests/browser/visual`) are not changed: the admin role renders the same DOM; the 11 known failures stay human task D-10.
- Cloud class 1.
- Not in this change: offers page, categories, regions, recipes pages (other gates), the backend, the unused `/bulk` product import client path, a "read only" hint text (open question 1), a change of the `canWrite` rules.
