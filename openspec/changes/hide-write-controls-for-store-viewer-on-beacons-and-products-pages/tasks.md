## 0. Preconditions

- [ ] 0.1 Branch from `eng/integration`; `cd admin-ui && npm ci`; `npm test`, `npm run lint`, `npm run typecheck` pass before any edit.
- [ ] 0.2 `git grep -n "canManageBeacon\|assignableStores\|<ProductsPage" admin-ui/src` still shows `BeaconsPage.tsx`, `BeaconsPage.test.ts` and the single caller `main.tsx`; re-read the role matrix in `design.md` against `BeaconAdminResource`, `AdminProductResource`, `AdminProductAvailabilityResource`, `CatalogImportSessionResource` and `BelegplanImportResource` (`@RolesAllowed`). If a backend rule changed, adapt the matrix first and say so in the PR. `ProductsPage` render sites: only `main.tsx:111` (already passes `user`); `ProductsPage.test.ts` imports pure helpers and renders no component, so making `user` required breaks no test; `npm run typecheck` proves it. Also confirm `grep -rn "products/bulk" admin-ui/src` still finds no rendered caller (deviation note in `proposal.md`).

## 1. Tests first (they fail before the code change)

- [ ] 1.1 `admin-ui/src/routes.test.ts`: add `canImportCatalog` rows: true for `admin`, `region-manager`, `store-manager`; false for `store-editor`, `store-viewer`, `"store-owner"`, `null`, `undefined`.
- [ ] 1.2 `admin-ui/src/BeaconsPage.test.ts`: with the existing `store`, `assignedBeacon` and `user(role, regionId, storeId)` helpers add rows: `canManageBeacon` is false for `store-viewer` on its own store's beacon and for an unknown role; true for `store-editor` and `store-manager` on their own store, false on another store; `assignableStores` is `[]` for `store-viewer`, length 1 for `store-editor`; new `canArchiveBeacon` is true for `admin`, `store-manager` (own store), `region-manager` (own region), false for `store-editor`, `store-viewer`, and false for a manager on an unassigned beacon.
- [ ] 1.3 `admin-ui/src/ProductsPage.test.ts`: `productControls` rows for the five roles, `null` and an unknown role (matrix in `design.md`).
- [ ] 1.4 New `admin-ui/tests/browser/store-staff-roles-catalog-ui.spec.ts`, modelled on `store-staff-roles-ui.spec.ts` (mock `/api/admin/me` with scope `store-1`, `/api/stores?*`, `/api/beacons**`, `/api/admin/products?*`, `/api/categories?*`; record every non-GET in `writes`): store-viewer on `/admin/next/beacons/` sees the beacon and none of "Bearbeiten", "Beacon anlegen", the row checkbox, "Auswahl zuweisen", the row menu; store-editor sees "Bearbeiten" and, in the row menu, "Freigeben" but not "Archivieren"; store-manager sees "Archivieren"; store-viewer on `/admin/next/products/` sees the list and none of "Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen", the import tablist; store-editor sees "Produkt anlegen", "Bearbeiten", "Löschen" but not "Verfügbarkeit" and not the import tablist; admin sees all (control). Each viewer test asserts `writes` equals `[]`.
- [ ] 1.5 Run the new unit rows and confirm the new rows fail: `cd admin-ui && node --import tsx --test src/routes.test.ts src/BeaconsPage.test.ts src/ProductsPage.test.ts`.

## 2. Implementation

- [ ] 2.1 `admin-ui/src/routes.ts`: add `canImportCatalog(role)` after `canManageOffers` with a doc comment (import sessions and availability, backend `admin`/`region-manager`/`store-manager`; backend stays authority).
- [ ] 2.2 `admin-ui/src/BeaconsPage.tsx`: import `canWrite`, `canManageStore` from `./routes`; `canManageBeacon` and `assignableStores` return false / `[]` first when `!canWrite(user.role)`; add exported `canArchiveBeacon`; use it for the "Archivieren" menu item and as a guard in `archiveBeacon` (`:478` area).
- [ ] 2.3 `admin-ui/src/ProductsPage.tsx`: `user: CurrentUser` required; export `productControls(role)`; gate "Produkt anlegen" (`:216`), "Erstes Produkt anlegen" (EmptyState action), row "Bearbeiten" and "Löschen", row "Verfügbarkeit", the import tablist and panel (`:391-398`), and the availability dialog render; also stop `startCreate`, `startEdit`, `deleteProduct` when `!controls.edit` (same guard as `releaseBeacon`). Keep the DOM of the admin unchanged.
- [ ] 2.4 `cd admin-ui && node --import tsx --test src/routes.test.ts src/BeaconsPage.test.ts src/ProductsPage.test.ts` passes.

## 3. Browser verification

- [ ] 3.1 `cd admin-ui && npx playwright test tests/browser/store-staff-roles-catalog-ui.spec.ts tests/browser/beacons.spec.ts tests/browser/products.spec.ts tests/browser/store-staff-roles-ui.spec.ts --project=functional --trace off` passes (admin tests unchanged).
- [ ] 3.2 `npx playwright test --project=a11y --trace off` for the beacons and products pages still passes; do not run `--update-snapshots`; visual baselines are untouched (the 11 known visual failures are human task D-10).

## 4. Final verification

- [ ] 4.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run check:bundle` all pass; budgets in `admin-ui/scripts/bundle-budget.json` unchanged; note the measured `initialJS` and the BeaconsPage/ProductsPage route sizes before/after in the PR (expected: tens of bytes).
- [ ] 4.2 `git diff --stat` shows only the files named in `proposal.md` Impact; no backend, OpenAPI or visual snapshot file.
- [ ] 4.3 `npx -y @fission-ai/openspec@1.3.1 validate hide-write-controls-for-store-viewer-on-beacons-and-products-pages --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [ ] 4.4 (Mensch: confirm the open questions in `design.md`, hint text and editor import rights, including the stated deviation from the EP-49 "bulk import" wording.)
