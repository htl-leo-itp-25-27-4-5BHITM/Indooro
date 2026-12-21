# Web frontends — agent guide

Verified against commit e62cf9cf (2026-12-18). If code moved, fix this page in the same PR.

## 1 What it is
- Live admin = React 19 / Vite 7 / TypeScript SPA in `admin-ui/`, served at `/admin/next/`. Hand-rolled router, no react-router, no server state library.
- Legacy static admin (`backend/indooro_server/src/main/resources/META-INF/resources/admin`) still ships but every legacy URL redirects to the SPA (`route-cutover.js`, all 10 flags `true`). Only `?legacy=1` shows it. Do not extend it.
- Also here: customer finder (`/customer/`, plain JS), `pilot-showcase/` (fictional-data demo, `/showcase/`), landing `docs/index.html` (GitHub Pages), `design-tokens/`, `web-quality/`. `app/` is dead.
- Not here: the backend API (see `docs/agents/` backend pages) and iOS.
- Static resources root: `backend/indooro_server/src/main/resources/META-INF/resources` (written R/ in prose only).

## 2 Layout
| Path | Role |
|---|---|
| `admin-ui/src/main.tsx` | SPA entry, router, session bootstrap, shell |
| `admin-ui/src/routes.ts` | role model, nav (`staffRoutes`, sidebar groups `navGroups` / `groupedRoutes`), access (`candidateAccess`) |
| `admin-ui/src/ConfirmDialog.tsx` | `confirmDialog()` and the shell host `ConfirmHost` (section 6b); styles `admin-ui/src/ConfirmDialog.css` |
| `admin-ui/src/*Page.tsx`, `Dashboard.tsx` | one file per page, pure helpers beside it (`storeSetup.ts`, `productStore.ts`, `auditLog.ts`) |
| `admin-ui/src/PageHeader.tsx`, `admin-ui/src/FilterBar.tsx`, `admin-ui/src/RowActions.tsx` | shared page patterns (section 6b), test `admin-ui/src/pagePatterns.test.ts` |
| `admin-ui/src/style.css` | shell and shared rules only; page rules go to the page stylesheet beside the page file (`admin-ui/src/StoresPage.css`, `admin-ui/src/AccessAssignmentsPage.css`, section 6b) |
| `admin-ui/src/api/` | `client.ts`, `errorMessages.ts`, `admin-ui/src/api/generated/schema.d.ts`, `types.ts`, wire helpers (`offers.ts`, `readiness.ts`, `searchIndex.ts`) |
| `admin-ui/src/editor/` | layout editor (section 4 map) |
| `admin-ui/scripts/` | `package-candidate.mjs`, `candidate-paths.mjs`, `bundle-budget.json`, `check-bundle-budget.mjs`, `serve-candidate.mjs`, `live-*.mjs` (manual) |
| `admin-ui/tests/browser/` | Playwright with mocked API; visual specs in the `visual` subfolder; `a11y*.spec.ts` |
| `admin-ui/tests/e2e/` | Playwright against real backend |
| `backend/indooro_server/src/main/resources/META-INF/resources/admin/` | legacy admin + `route-cutover.js`; its subfolder next (gitignored) is the build output |
| `backend/indooro_server/src/main/resources/META-INF/resources/customer/` | customer finder (`app.js`, `api.js`, `layout.js`, `map.js`, `route.js`, `list.js`) |
| `pilot-showcase/` | standalone React demo, own tests and budget |
| `design-tokens/` | `tokens.json`, `build.mjs`, `build-swift.mjs`, committed `design-tokens/dist` |
| `web-quality/` | Playwright visual + a11y gate for `backend/indooro_server/src/main/resources/META-INF/resources/index.html` and `backend/indooro_server/src/main/resources/META-INF/resources/customer/` only |
| `docs/index.html` | marketing landing (own CSS, no tokens, no tests); different from `backend/indooro_server/src/main/resources/META-INF/resources/index.html` (LeoCloud launcher) |
| `app/` | DEAD prototypes (`app/README.md`), not deployed |

## 3 Entry points
Build and serve:
- `cd admin-ui && npm run package:candidate` = typecheck + `vite build` (base `/admin/next/`, `admin-ui/vite.config.ts`) + `admin-ui/scripts/package-candidate.mjs`. That script copies the vite `dist` output into the gitignored build dir (folder admin/next) under the static resources root and writes an `index.html` copy into each dir in `nestedEntries`.
- Quarkus serves static files only (no SPA fallback), so every route dir needs its own copy.
- Maven does NOT build the SPA (no frontend step in `backend/indooro_server/pom.xml`). CI does: `.github/workflows/ci.yaml` jobs `backend-test` and the image job. A local `mvn quarkus:dev` without `package:candidate` redirects `/admin/` to a 404. Same for `/showcase/` (`pilot-showcase` `npm run package:backend`).
- Cutover flags: `backend/indooro_server/src/main/resources/META-INF/resources/admin/route-cutover.js` `ROUTE_CUTOVER` (dashboard, regions, stores, storeDetail, beacons, products, categories, recipes, editor, diagnostics). Test: `backend/indooro_server/src/test/js/admin-route-cutover.test.mjs`.

Adding a route touches these places (all five):
1. `admin-ui/src/main.tsx`: `const X = lazy(() => import("./X")...)` plus a branch in the `window.location.pathname.includes(...)` chain.
2. `admin-ui/src/routes.ts`: `candidateAccess` branch (exact pathname, with and without trailing slash); `staffRoutes` only if it belongs in the nav.
3. `admin-ui/scripts/candidate-paths.mjs`: `nestedEntries`.
4. `admin-ui/scripts/bundle-budget.json`: entry under `routeJS.routes` and `routeOwnJS.routes` keyed `src/<Page>.tsx`.
5. Tests: `admin-ui/src/mainLazyRoutes.test.ts` (page list), `admin-ui/src/routes.test.ts`, `admin-ui/src/pageTitle.ts` (title per path) and a Playwright spec in `admin-ui/tests/browser/`.

Role checks live in: `admin-ui/src/routes.ts` (`isStoreScoped`, `canWrite`, `canManageStore`, `canManageOffers`, `canImportCatalog`, `visibleRoutes`, `candidateAccess`), `admin-ui/src/editor/readOnly.ts` (`isEditorReadOnly`, `guardReadOnly`), and page-local checks on the `user` prop (`CurrentUser`): `productControls` (`ProductsPage.tsx`), `canManageBeacon`, `canArchiveBeacon`, `assignableStores` (`BeaconsPage.tsx`). Controls the backend refuses for a role are not rendered (hide, never disable). Roles: `admin`, `region-manager`, `store-manager`, `store-editor`, `store-viewer`. UI gating is presentation only, the backend decides.

## 4 Feature map
| Feature | Status | Key files | Spec | Tests |
|---|---|---|---|---|
| Shell, role nav, session bootstrap | WORKS | `main.tsx`, `routes.ts`, `PageState.tsx` | `openspec/specs/admin-role-access-control/spec.md` | `routes.test.ts`, `admin-ui/tests/browser/candidate.spec.ts`, `store-staff-roles-ui.spec.ts` |
| Regions, Stores, Store detail, setup checklist | WORKS | `RegionsPage.tsx`, `StoresPage.tsx`, `StoreCreatePage.tsx`, `StoreDetailPage.tsx`, `StoreSetupSection.tsx` | `openspec/specs/admin-platform-management/spec.md` | `*Page.test.ts`, `store-detail.spec.ts`, e2e `store-setup.spec.ts` |
| Store release / withdraw | WORKS (while readiness has blocking findings the release button is a warning button with an inline warning; still enabled, `admin-ui/src/storeRelease.ts`) | `StoreDetailPage.tsx`, `StoreSetupSection.tsx` (hands the readiness report up via `onReadiness`) | `openspec/specs/admin-platform-management/spec.md` | e2e `release.spec.ts`, `admin-ui/tests/browser/store-detail-release.spec.ts` |
| Beacons CRUD / assign | WORKS (write controls per role: `canManageBeacon`, `canArchiveBeacon`, `assignableStores`) | `BeaconsPage.tsx` | `openspec/specs/admin-platform-management/spec.md` | `BeaconsPage.test.ts`, `beacons.spec.ts`, `admin-ui/tests/browser/store-staff-roles-catalog-ui.spec.ts` |
| Beacon inventory CSV import | UNVERIFIED (mocked only) | `BeaconInventoryImport.tsx`, `beaconInventoryCsv.ts` | `openspec/specs/admin-platform-management/spec.md` (requirements "Beacon inventory import ..." and "Radio values in an inventory ...") | `beacon-inventory-import.spec.ts` |
| Products, CSV bulk import | WORKS | `ProductsPage.tsx`, `CatalogImport.tsx`, `catalogCsvImport.ts`, `catalogImportRunner.ts` | `openspec/specs/admin-platform-management/spec.md` | `ProductsPage.test.ts`, e2e `catalog-import.spec.ts`; form helpers `validateProductDraft`, `productPayload` in `ProductsPage.tsx`; "CSV-Import" and "Belegplan-Import" open the panel and the file chooser in one click (also when the panel is open), the panel closes with "Schließen" and keeps a staged file; browser test `admin-ui/tests/browser/products.spec.ts`; spec `catalog-maintenance-operations` |
| Catalog import sessions, Belegplan PDF import, availability dialog | UNVERIFIED (mocked only) | `CatalogImportSessionPanel.tsx`, `BelegplanImportPanel.tsx`, `ProductAvailabilityDialog.tsx` | `openspec/specs/catalog-maintenance-operations/spec.md` (sessions, availability), `openspec/specs/pdf-catalog-import/spec.md` (Belegplan) | `catalogImportSession.test.ts`, `belegplanImport.test.ts` |
| Categories, Recipes (admin only) | WORKS (category import: parse, preview, confirm, `POST /api/categories/bulk`, in `CatalogImport.tsx`) | `CategoriesPage.tsx`, `CatalogImport.tsx`, `RecipesPage.tsx`, `RecipesPage.logic.ts` | `openspec/specs/admin-recipe-product-mapping-selection/spec.md` | `RecipesPage.test.ts`, `recipes.spec.ts` |
| Readiness, Offers, Search index, Access assignments, Audit log, Anchor print | UNVERIFIED (mocked only) | `ReadinessPage.tsx`, `OffersPage.tsx`, `SearchIndexPage.tsx`, `AccessAssignmentsPage.tsx`, `AuditLogPage.tsx`, `AnchorPrintPage.tsx` | `openspec/specs/store-layout-management/spec.md` (readiness), `openspec/specs/store-offers/spec.md`, `openspec/specs/admin-platform-management/spec.md` (search index, audit), `openspec/specs/admin-role-access-control/spec.md` (access), `openspec/specs/qr-anchor-positioning/spec.md` (anchor print) | matching `tests/browser/*.spec.ts` |
| Diagnostics | WORKS | `DiagnosticsPage.tsx` (`limit=50` for both lists; the spec says up to 50) | `openspec/specs/admin-dashboard/spec.md` | `diagnostics.spec.ts` |
| Editor core (draw, move, resize, inspector, validate, undo, multi-select) | WORKS | see editor map below | `openspec/specs/store-layout-management/spec.md` | `admin-ui/src/editor/editor.test.ts`, `editor-*.spec.ts`, e2e `layout-edit.spec.ts` |
| Editor publish / restore / diff | WORKS | `EditorRoute.tsx`, `admin-ui/src/editor/publications.ts`, `admin-ui/src/editor/versionDiff.ts` | same | e2e `layout-edit.spec.ts`, `release.spec.ts` |
| Route preview, reachability, coverage overlays | UNVERIFIED (TS ports; parity with Java/Swift only vector-guarded) | `admin-ui/src/editor/routePreview.ts`, `reachability.ts`, `coverage.ts` + `*.worker.ts` | `openspec/specs/store-layout-management/spec.md` | `reachability.test.ts`, `routePreview.test.ts` |
| Underlay, floorplan SVG import, plan review | underlay and plan review UNVERIFIED (mocked); SVG import WORKS (client) | `admin-ui/src/editor/UnderlayPanel.tsx`, `floorplan*.ts`, `PlanReviewPanel.tsx` | `openspec/specs/editor-floorplan-underlay/spec.md` | `underlay.test.ts`, `floorplanHostile.test.ts` |
| Global (legacy API) editor | LEGACY (admin only, no `storeId`) | `LegacyEditorRoute.tsx` | none | `legacy-editor.spec.ts` |
| Customer finder | WORKS (mocked API) | `backend/indooro_server/src/main/resources/META-INF/resources/customer/*.js` | `openspec/specs/customer-web-experience/spec.md` | `backend/indooro_server/src/test/js/customer-*.test.mjs`, `web-quality/tests/pages.spec.mjs` |
| Pilot showcase | WORKS | `pilot-showcase/src` | `openspec/specs/customer-web-experience/spec.md` | vitest, Playwright e2e/visual/a11y |
| Design tokens | WORKS (web); Swift output UNVERIFIED here | `design-tokens/build.mjs` | `openspec/specs/ui-quality/spec.md` | `design-tokens/build.test.mjs` |
| Bundle gate | WORKS | `admin-ui/scripts/check-bundle-budget.mjs` | `openspec/specs/admin-ui-bundle-gate/spec.md` | `bundleGate.test.ts`, `mainLazyRoutes.test.ts` |
| Legacy admin | LEGACY | `backend/indooro_server/src/main/resources/META-INF/resources/admin/app.js`, `editor.js`, `core.js` | `openspec/specs/admin-dashboard/spec.md` (stale) | root `npm run admin:verify` |
| `app/`, `docs/index.html` | `app/` LEGACY/dead; landing UNVERIFIED (no test, hosting unverified) | | | none |

Editor module map (`admin-ui/src/editor/`):
| Concern | Files and symbols |
|---|---|
| State + commands | `model.ts`: `EditorState`, `EditorCommand`, `applyCommand`, `createEditorState`, `documentSignature` |
| Undo / redo | `model.ts`: `undo`, `redo`, `MAX_HISTORY = 80` (spec says 50) |
| Selection, bulk edit | `selection.ts`, `applyCommand` (move/align many) |
| Validation | `validation.ts`: `validateLayout`, `ANCHOR_ID_PATTERN` |
| Autosave | `localDraft.ts`, `useLocalDraft.ts`, `DraftRestoreBanner.tsx`: localStorage only (`DRAFT_KEY_PREFIX`, 30 days, `MAX_DRAFT_CHARS`). Nothing is sent to the server. Server save is the explicit "draft" POST. |
| Reachability | `reachability.ts` (port of Java analyzer; imports `backend/indooro_server/src/main/resources/readiness/reachability-rule.json`), `reachability.worker.ts`, `useReachability.ts`, `ReachabilityPanel.tsx` |
| Route preview | `routePreview.ts`, `routePreview.worker.ts`, `useRoutePreview.ts`, `RoutePreviewPanel.tsx` |
| Coverage | `coverage.ts`, `coverage.worker.ts`, `useCoverageOverlay.ts`, `CoveragePanel.tsx` |
| Underlay | `underlay.ts`, `underlayAlignment.ts`, `UnderlayPanel.tsx` |
| Templates | `shelfTemplates.ts`, `TemplatePanel.tsx`, `RepeatLinePanel.tsx`; store-size presets inline in `LayoutEditor.tsx` |
| Floorplan import | `floorplanXml.ts` (own tokenizer), `floorplanSvg.ts`, `floorplanApply.ts`, `useFloorplanImport.ts`, `FloorplanImportPanel.tsx` |
| Plan review | `planReport.ts`, `usePlanReview.ts`, `PlanReviewPanel.tsx`, `PlanReviewLayer.tsx` |
| Read-only | `readOnly.ts` |
| Publish flow | `admin-ui/src/EditorRoute.tsx`: `saveDraft` (POST `.../layout/versions`), `publish` (POST `.../versions/{id}/activate`), `restore` (POST `.../restore`); history/diff in `publications.ts`, `versionDiff.ts` |
| Control parity list | `legacy-parity-map.json` (tested by `legacy-parity-map.test.ts`) |
| Canvas colours | Theme: tokens `--ind-color-admin-editor-sheet`, `-sheet-border`, `-grid-line`, `-element-outline`, `-issue-stroke`, `-overlay-danger`, `-overlay-warning` (dark values in `design-tokens/tokens.json`), applied by the classes `le-sheet`, `le-grid-line`, `le-el` (+ `le-active`, `le-issue`), `le-label`, `le-overlay-*` in `admin-ui/src/editor/LayoutEditor.css`; no hex literal for these in the SVG. Element fills stay the same in both themes (`ELEMENT_COLORS` in `admin-ui/src/editor/canvasTheme.ts`); label ink is white or `LABEL_INK`, whichever has more contrast (`labelNeedsDarkInk`). Test: `admin-ui/src/editor/canvasTheme.test.ts` (reads the token source), `admin-ui/tests/browser/editor-canvas-theme.spec.ts`. The customer-view preview (`MobileCurrentPreview.tsx`) and anchor print stay light. |
| UI shell | `LayoutEditor.tsx` (toolbar JSX is one long line), `LayoutEditor.css`, `MobileCurrentPreview.tsx`. Store route chrome (canvas pattern): `EditorRoute.tsx` passes the `chrome` prop (`meta`, `note`, `links`) and `EditorRoute.css` styles it. One header line (h1 "Layout Editor" with store name, meta, save state, save, release note, publish); file actions (`Grundriss importieren`, `JSON exportieren`, `JSON importieren`) and the links `Vorschau & Versionen`, `Store-Detail öffnen` sit at the top of the left panel; wraps below 1380 px. The legacy global editor keeps the old header. |

## 5 How to …
**Add an admin page/route**
1. Create a new page file `XPage.tsx` in `admin-ui/src` exporting `XPage({ api, user })`; use `createApiClient` from `admin-ui/src/api/client.ts` (passed in as `api`).
2. Do the five edits listed in section 3.
3. Run `cd admin-ui && npm run typecheck && npm test && npm run package:candidate && npm run verify:candidate && npm run check:bundle`.
4. Add a new `x.spec.ts` in `admin-ui/tests/browser` (copy `regions.spec.ts`); run `npx playwright test tests/browser/x.spec.ts --project=functional`.
5. Add the page to the screens list in `admin-ui/tests/browser/visual/screens.spec.ts` and update baselines (below).

**Add a field to an existing form + API type**
1. Backend DTO and `openspec/specs/shared-api/openapi.yaml` first; then `npm run contract:types` at repo root regenerates `admin-ui/src/api/generated/schema.d.ts` (never edit by hand; CI runs `contract:types:check`).
2. Page file (`XPage.tsx`): update the hand-written interface in that file, form state, payload, table column. `tsc` does NOT catch drift between this interface and the generated schema.
3. Error text: `admin-ui/src/api/errorMessages.ts` maps backend `code` to German; field errors via `formErrors.ts`.
4. Update the page unit test and the browser spec mock payloads (`admin-ui/tests/browser/support`, `admin-ui/src/fixtures/`).
5. Run unit + that browser spec.

**Change an editor tool**
1. New or changed operation: add a variant to `EditorCommand` and a case in `applyCommand` (`admin-ui/src/editor/model.ts`); keep it pure so undo works (history is stored inside `applyCommand`).
2. UI hook-up in `LayoutEditor.tsx`; respect `readOnly` (`guardReadOnly`, `canWrite`).
3. Validation rule: `validation.ts`. Routing semantics: change `reachability.ts`/`routePreview.ts` AND the Java/Swift side; parity vectors are the only guard.
4. Update `legacy-parity-map.json` if a control is added or removed.
5. Tests: `admin-ui/src/editor/editor.test.ts` (logic), `tests/browser/editor*.spec.ts` (UI). Check the editor chunk limits with `npm run check:bundle`.

**Add a role-dependent control**
1. Pick or add a predicate in `admin-ui/src/routes.ts` next to `canWrite`/`canManageStore`. Do not compare role strings in pages.
2. Page receives `user: CurrentUser`; hide the control with the predicate (hide, never disable). Examples: `StoreDetailPage.tsx` (`canWrite`/`canManageStore`), `BeaconsPage.tsx` (`canManageBeacon`, `canArchiveBeacon`), `ProductsPage.tsx` (`productControls`).
3. The backend must enforce the same rule; check the endpoint in the backend roles matrix.
4. Test: `routes.test.ts` plus `admin-ui/tests/browser/store-staff-roles-ui.spec.ts` (log in with a role fixture).

**Update visual baselines**
- Baselines are Linux PNGs. Never commit macOS screenshots. Never loosen thresholds.
- Run `scripts/visual-baselines.sh admin-ui [ref]` (needs `gh`; dispatches the "Visual baselines" workflow, `.github/workflows/visual-baselines.yaml`, downloads PNGs into `admin-ui/tests/browser/visual/screens.spec.ts-snapshots/`). Push the source branch first. Details: `docs/guides/visual-baselines.md`. Other projects: `pilot-showcase`, `web-quality`, `all`.

**Change a design token**
1. Edit `design-tokens/tokens.json` (DTCG).
2. `node design-tokens/build.mjs` writes `design-tokens/dist/{tokens.css,tokens.ts,admin-ui.css,pilot-showcase.css}` and `backend/indooro_server/src/main/resources/META-INF/resources/design-tokens/tokens.css`. `node design-tokens/build-swift.mjs` writes `swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift`. Commit all outputs.
3. Verify: `node --test design-tokens/build.test.mjs && node design-tokens/build.mjs --check` (CI `contract` job does this).
4. Token changes move pixels: regenerate visual baselines for `admin-ui`, `pilot-showcase`, `web-quality`.
5. Consumers: `admin-ui/src/main.tsx` (`admin-ui.css`), `pilot-showcase/src/main.tsx`, `backend/indooro_server/src/main/resources/META-INF/resources/customer/index.html`, `backend/indooro_server/src/main/resources/META-INF/resources/index.html`, Swift. NOT consumed: legacy `backend/indooro_server/src/main/resources/META-INF/resources/admin/app.css`, `docs/index.html`.

**Change the customer finder**: edit `backend/indooro_server/src/main/resources/META-INF/resources/customer/*.js`; run `node --test backend/indooro_server/src/test/js/customer-*.test.mjs` and `cd web-quality && npm test`. API calls only in `backend/indooro_server/src/main/resources/META-INF/resources/customer/api.js` (anonymous, `credentials: "omit"`).

## 6 Patterns and conventions that must be followed
- Pages are `React.lazy` and never imported statically in `main.tsx` (enforced by `admin-ui/src/mainLazyRoutes.test.ts`; budget in `admin-ui/scripts/bundle-budget.json`: initialJS 300000 raw / 100000 gzip, chunkJS 120000, per-route entries).
- Heavy editor panels are lazy too (`admin-ui/src/editor/storePanelsLazy.test.ts`, `planReviewLazy.test.ts`); do not import them statically from `LayoutEditor.tsx`. Heavy computation runs in `*.worker.ts`.
- All HTTP through `createApiClient` (`admin-ui/src/api/client.ts`): same-origin `/api/*` only, `credentials: "same-origin"`, `redirect: "manual"`, typed `ApiClientError` kinds (`unauthorized`, `forbidden`, `validation`, `conflict`, `server`, `network`, `invalid-response`). No tokens in JS; auth is the OIDC session cookie.
- Session/401: boot calls `GET /api/admin/me` (`main.tsx`). `unauthorized` shows "Sitzung abgelaufen" + `SignInAgainButton` (`PageState.tsx`), no auto-redirect. `forbidden` shows `ForbiddenIdentity.tsx`. Logout is a link to `/admin/logout`.
- Types for new code: use `components["schemas"][...]` from `admin-ui/src/api/types.ts` (generated). Examples: `accessAssignments.ts`, `catalogImportSession.ts`, `belegplanImport.ts`. Most older pages declare their own interfaces; do not copy that.
- Logic goes in plain `.ts` next to the page so it is testable with `node --test` (no React rendering in unit tests).
- UI text is German. Accessibility: axe wcag2a/2aa/21a/21aa, `admin-ui/tests/browser/a11y-known.json` is `[]` (keep it empty).
- Generated files not to edit: `admin-ui/src/api/generated/schema.d.ts`, `design-tokens/dist/*`, `backend/indooro_server/src/main/resources/META-INF/resources/design-tokens/tokens.css`, `IndooroTokens.swift`, `backend/indooro_server/src/main/resources/META-INF/resources/admin/types/api.d.ts`, `backend/indooro_server/src/main/resources/META-INF/resources/customer/types/api.d.ts`.

## 6b Design rules (shared page patterns)
Rules and reasons: `DESIGN.md` (repository root), change `openspec/changes/archive/2026-12-16-restructure-admin-workspace-density`. Use these building blocks instead of new markup; accessible names and roles stay as they were.
| Need | Use | Contract |
|---|---|---|
| Page header line | `PageHeader` (`admin-ui/src/PageHeader.tsx`) | `title`, `meta?` (count, state pill or store code, muted, after the title), `actions?` (right, same line, at most one primary), `level?` (1 default, 2 inside a page with an h1). No eyebrow, no sentence repeating the title; help goes next to its control. |
| One line of filters | `FilterBar` + `FilterField` (`admin-ui/src/FilterBar.tsx`, code in `PageHeader.tsx`) | `FilterBar`: `label` (name of the search landmark), `actions?` (submit/reset, end of line), `action`/`method` or `onSubmit`. `FilterField`: `label` (names the control), `size?` `"wide"` or `"narrow"`. A plain `form`, no card. |
| Table row actions | `RowActions` (`admin-ui/src/RowActions.tsx`, code in `PageHeader.tsx`) with `RowMenu` | `primary` (the most frequent action as link or button), `menuLabel` + `menu(close)` for the rest. Delete lives in the menu and keeps its confirmation. Last column header is "Aktionen". |
| Confirm a destructive or hard-to-undo action | `confirmDialog` (`admin-ui/src/ConfirmDialog.tsx`) | `if (!await confirmDialog({ title, body?, confirmLabel, danger? })) return;`. `title` is the question, `body` the consequences, `confirmLabel` names the action (never "OK"), `danger: true` for delete, archive, release, withdraw (danger style, first focus on "Abbrechen"). A native modal `<dialog>` rendered once by `ConfirmHost` in `admin-ui/src/main.tsx`: focus moves in, Tab stays inside, Escape and "Abbrechen" resolve `false`, focus returns to the trigger (or to the row-menu button when the trigger sat in a closed menu). Calls queue; without a mounted host the answer is `false`. `confirmThen(message, confirmLabel, action, danger = true)` is the one-line form for a single message (split into title and body at the first "?"); it keeps route-own JS small (the store detail page has about 6 bytes gzip of headroom). No `window.confirm` anywhere. Import it from `./ConfirmDialog` only (it sits in the shell chunk because `main.tsx` imports it; `admin-ui/src/ConfirmDialog.css` is imported by `main.tsx`, not by the component, so `node --test` can load pages). |
| Section inside a page | `.page-section` (+ `.page-section-heading`) | divider and heading, not a card (`.notice`/`.panel` only for a separate object) |
| Page root and rhythm | `className="page <name>-page"` | `.page` is a one-column grid with the standard gap |
| Workspace pattern | `.page-split` with `.page-split-main` and `.page-split-side` | main column and a side column of 280 to 22rem; one column below 1100 px |

Page stylesheets: a page that needs rules owns one file beside it (`admin-ui/src/StoresPage.css`, `admin-ui/src/StoreDetailPage.css`, `admin-ui/src/ReadinessPage.css`, `admin-ui/src/Dashboard.css`, `admin-ui/src/ProductsPage.css`, `admin-ui/src/BeaconsPage.css`, `admin-ui/src/CategoriesPage.css`, `admin-ui/src/SearchIndexPage.css`, `admin-ui/src/RecipesPage.css`, `admin-ui/src/EditorRoute.css`, `admin-ui/src/AuditLogPage.css`, `admin-ui/src/DiagnosticsPage.css` exist; the four store pages and `EditorRoute.css` (editor chrome) hold their rules, `admin-ui/src/ProductsPage.css` and `admin-ui/src/BeaconsPage.css` hold the table and selection-bar rules). `admin-ui/src/main.tsx` imports them after `admin-ui/src/style.css`, so a page rule of equal specificity wins over a shared one. Scope every selector under the page root class, use tokens (`--surface`, `--border`, `--ind-space-*`), never literals. A new page CSS file needs one import line in `admin-ui/src/main.tsx` (route styles are eager, see the comment there); the CSS budget in `admin-ui/scripts/bundle-budget.json` is the limit. Do not add page rules to `admin-ui/src/style.css`.

Shell: masthead 52 px, content column max 1800 px with 1.25 rem top and 1.5 rem side padding. Sidebar: three labelled groups (Betrieb, Katalog, Verwaltung) from `navGroups` in `admin-ui/src/routes.ts`; a group without a visible entry for the role disappears, every `staffRoutes` path must sit in exactly one group (`admin-ui/src/routes.test.ts`). The current page is marked by tint, heavier weight, a full 1 px ring and a filled dot inside the pill, never a side stripe. Reduced motion: scrolling is instant and transitions may only fade or recolour (`admin-ui/src/style.css`); a new keyframe animation must be opacity-only or get a reduced variant (the spinner pulses instead of turning). Focus ring is `--focus-on-light` everywhere except on the masthead (`--focus-on-dark`); do not set an outline colour per component.

### Copy rules and shared text helpers
Rules and reasons: "Copy" in `DESIGN.md`. In code:
- One form of address: Sie/Ihr, never du/dein. The one visible word for a shop is **Store** (not Markt, Filiale); roles read "Store-Manager", "Store-Mitarbeiter (Bearbeiten)", "Store-Mitarbeiter (nur Lesen)". Route paths and code identifiers keep their names. Text the UI writes itself uses real umlauts; data from the database stays as stored.
- Numbers and dates only through `admin-ui/src/format.ts` (re-exported by `PageState.tsx`): `formatNumber`, `formatPercent`/`formatShare` ("63,3 %"), `formatMetres`, `formatEuro`, `formatDateTime`/`formatDate`/`formatTime`, `localizeDecimals` (decimal comma in backend messages). Units follow after a no-break space. No `toLocaleString` or `toFixed` for text shown to staff. Numeric table columns use `cell-num` (right, tabular figures); time cells `cell-time`; `cell-nowrap` keeps a name on one line.
- Backend codes get a German label first and the code as secondary monospace text (`<small className="code-secondary"><code>CODE</code></small>`): `admin-ui/src/findingCodes.ts` (`findingLabel` for the readiness finding codes, with a fallback label for unknown codes; `findingCodes.test.ts` reads the Java sources and fails when the backend emits a code without a label), `admin-ui/src/auditLabels.ts` (audit entity and action), `profileLabel` in `admin-ui/src/readinessProfile.ts`. Rejected import rows show the German server message with the code as secondary text.
- Tables fit their container. Columns hide by container width (`col-xwide` 1240, `col-wide` 1000, `col-low` 820, `col-mid`/`col-id` 620 px), rows become cards at 615 px, codes and addresses wrap (`cell-code`, `cell-wrap`), notes shorten to one line (`note-clamp`). A new column needs a priority class or the row actions leave the view.
- Layout check: `admin-ui/tests/browser/layout-guard.spec.ts` opens every route with many and long rows at 18 widths and fails on sideways page scroll, squeezed text and tables that hide columns. A new route goes into `DENSE_ROUTES` in `admin-ui/tests/browser/support/denseApi.ts` together with its fixture.
- Bundle budget: `PageHeader.tsx` holds `PageHeader`, `FilterBar`/`FilterField`, `DataTable` and `RowActions` on purpose, because `main.tsx` renders the header and so the module sits in the initial chunk; `format.ts` is pulled in by `main.tsx` (`LOCALE`). Do not move these into a separate lazy module: every route would carry its own copy and exceed its `routeOwnJS` limit. `readinessProfile.ts` and `auditLabels.ts` are small on purpose so the store and diagnostics pages do not load the finding labels or the audit page helpers.

## 7 Traps
- Missing `nestedEntries` entry: build passes, the route works after in-app navigation, but a direct URL gives 404 on Quarkus.
- Router order: `main.tsx` uses substring `includes()`; a new path containing an earlier fragment (`/stores`, `/editor`, `/access`) can mis-route. Put specific paths first.
- `candidateAccess` has an exact-match branch per path; an unlisted path returns `missing` ("Seite nicht gefunden").
- Confirmations are `confirmDialog` (section 6b), asynchronous: a call site must be an `async` function or chain `.then`. Playwright specs cannot use `page.on("dialog")` for them; use `answerConfirms` from `admin-ui/tests/browser/support/confirm.ts` (answers in the background, so wait for the effect with a web-first assertion, and `await log.settled` before the next click on a same-named control: the open dialog makes `getByRole("button", { name: "Löschen" })` ambiguous). `beforeunload` is still a native dialog. The manual live scripts `admin-ui/scripts/live-*.mjs` still answer the old native dialog with `page.on("dialog")` (UNVERIFIED, not converted, they need a disposable local stack and some drive the legacy editor); convert them before the next live run.
- Hand-written DTO interfaces are not checked against `schema.d.ts`; a backend field rename passes `tsc`.
- Autosave means localStorage only. A cleared browser loses the draft.
- Same-name modules: `admin-ui/src/readiness.ts` vs `admin-ui/src/api/readiness.ts` (same for `offers`, `searchIndex`): logic vs wire types.
- Editor ports (`reachability.ts`, `routePreview.ts`) duplicate Java/Swift logic; `reachability.ts` imports a backend resource JSON by relative path, moving it breaks the web build. A third A* copy is in `pilot-showcase`, a fourth in `backend/indooro_server/src/main/resources/META-INF/resources/customer/route.js`.
- Legacy admin: `backend/indooro_server/src/test/js/*.test.mjs` and `backend/indooro_server/src/test/playwright/*.spec.mjs` (CI `.github/workflows/extra-tests.yaml`) test code that users never see. Editing `backend/indooro_server/src/main/resources/META-INF/resources/admin/app.js` changes nothing in production. Greps return legacy hits; exclude `backend/indooro_server/src/main/resources/META-INF/resources/admin/`.
- the gitignored build dir (resources root, folder admin/next) and the gitignored showcase build dir (resources root, folder showcase) are gitignored build output; do not look for sources there.
- Stale docs: `docs/admin-rebuild/ROUTE_CUTOVER.md` section "Editor cutover and rollback" says `editor` is `false` (code: `true`); `admin-ui/README.md` says no route is cut over (false). `openspec/specs/admin-dashboard/spec.md`: the role matrix matches `staffRoutes`; the table, bulk import and form requirements still carry lists from the legacy admin (read the status notes: product import accepts `.csv` only, category import commits via `POST /api/categories/bulk` (existing codes refused in the preview), beacon UUID is exactly 32 hex digits (requirement text aligned 2026-12-18), readiness also uses `PRODUCT_NO_SHELF`). `docs/guides/ui-quality-gates.md` axe widths may differ from `admin-ui/tests/browser/a11y.spec.ts` (UNVERIFIED which is right).
- Two "landing" pages: `docs/index.html` (no gate, `web-quality` does not cover it) and `backend/indooro_server/src/main/resources/META-INF/resources/index.html`.
- `web-quality` fixture server: customer finder is never tested against a real backend in CI.
- `app/` and `scripts/orchestrator.js` at repo root: UNVERIFIED purpose; do not touch.

- Lazy-loading a part of a page only works if the lazy chunk and the page share no runtime module: rollup then hoists the shared module into the page chunk, the lazy chunk imports the page chunk, the page loses its `src/<Page>.tsx` manifest key and `check:bundle` no longer enforces its route budget (only a warning). `admin-ui/src/ProductsPage.tsx` loads `ProductAvailabilityDialog` lazily and therefore defines `availabilityLabel` itself; the import panels (`ProductCsvImport`, `BelegplanImportPanel`) cannot be lazy because they share `productKeys` with the page.
- Bundle gate counts shared components per route: `routeOwnJS` of a page includes `FilterBar`, `RowActions` and `RowMenu` (`PageHeader` is imported by the shell, so it sits in the initial chunk and is free). `admin-ui/src/StoresPage.tsx` was left with about 75 bytes of headroom; a page that adopts all three needs the room in its own budget, so trim the page rather than raise `admin-ui/scripts/bundle-budget.json`.

## 8 Tests
| Scope | Command (dir) | Needs |
|---|---|---|
| admin-ui unit (727 cases, last run green) | `npm ci && npm test` (`admin-ui/`) | node 22.13+ |
| types, lint | `npm run typecheck`, `npm run lint` (`admin-ui/`) | |
| package + gate | `npm run package:candidate && npm run verify:candidate && npm run check:bundle` | |
| browser (mocked API) | `npm run test:browser` (packages first); single: `npx playwright test tests/browser/editor.spec.ts --project=functional`; port `ADMIN_TEST_PORT` | `npx playwright install chromium` |
| visual | `npm run test:visual` (Linux baselines only; fails on macOS) | Linux/CI |
| e2e (real backend) | `E2E_DB_HOST=127.0.0.1 E2E_DB_PORT=5433 E2E_WITH_OPENSEARCH=true npm run test:e2e` | Postgres 16, OpenSearch, built jar (`admin-ui/README.md`) |
| e2e helpers only | `npm run test:e2e:unit` | none |
| live parity | `npm run test:live*` | local Keycloak stack, `docs/admin-rebuild/LIVE_STACK.md` |
| legacy admin (repo root) | `npm run admin:verify` (= `admin:build`, `admin:test`, `admin:smoke`) | root `npm ci`; `admin-smoke-contract.test.mjs` fails without it (missing `ajv`) |
| contract / types | `npm run contract:types:check`, `npm run contract:lint` (root) | |
| tokens | `node --test design-tokens/build.test.mjs && node design-tokens/build.mjs --check` | |
| density measurement (local stack) | `scripts/dev/seed_density_demo.py`, dev server `scripts/dev/admin-density.vite.config.mjs`, then `scripts/dev/measure_admin_density.py` (usage in its docstring) | running backend + Keycloak, `pip install playwright` |
| web-quality | `cd web-quality && npm ci && npx playwright install chromium && npm test` | |
| showcase | `cd pilot-showcase && npm ci && npm test && npm run build && npm run test:e2e && npm run test:visual && npm run check:bundle` | |
- CI: `.github/workflows/ci.yaml` (jobs `contract`, `backend-test`, `admin-ui-browser`, `pilot-showcase-browser`, `web-quality`, image build), `.github/workflows/admin-e2e.yaml`, `.github/workflows/extra-tests.yaml`, `.github/workflows/visual-baselines.yaml`.
- Playwright, e2e and live suites were not run in the review; only unit, typecheck and tokens check were.

## 9 Read next
- `openspec/specs/admin-platform-management/spec.md`, `openspec/specs/admin-role-access-control/spec.md`, `openspec/specs/store-layout-management/spec.md`, `openspec/specs/admin-ui-bundle-gate/spec.md`, `openspec/specs/admin-ui-e2e/spec.md`, `openspec/specs/ui-quality/spec.md`, `openspec/specs/customer-web-experience/spec.md`, `openspec/specs/shared-api/openapi.yaml`.
- `DESIGN.md` (repository root; admin design rules, section 6b), `docs/guides/visual-baselines.md`, `docs/guides/ui-quality-gates.md`, `admin-ui/README.md` (e2e section), `design-tokens/README.md`.
- Other pages in `docs/agents/` for the backend endpoints a page calls.
- Store detail structure: main column = set-up checklist, beacons (`beaconView` in `admin-ui/src/storeRelease.ts`: more than 7 beacons show the first 5 with an in-place toggle), history; side column = release, layout versions, master data, archive. Its own-JS budget (`routeOwnJS`, 11000 gzip) has about 20 bytes of headroom: trim code before touching `admin-ui/scripts/bundle-budget.json`.
- Store detail (`admin-ui/src/StoreDetailPage.tsx`) writes its beacon table by hand (`data-table`, `data-label`, `data-row-actions`, `.row-actions`) instead of importing `DataTable` and `RowActions`: the import split those components into shared chunks and pushed `admin-ui/src/StoresPage.tsx` over its own-JS budget by 63 bytes. Keep the markup in step with `admin-ui/src/DataTable.tsx` if that changes.
- `.table-scroll` in `admin-ui/src/style.css` covers its scroll shadows with `--scroll-cover`: `--page` by default, `--surface` inside `.notice` and `.panel`. A table in another card-like container needs the same one-line override.
- The measurement script (`scripts/dev/measure_admin_density.py`) takes the first store-detail row from `main ol.setup-steps > li, main .data-table tbody tr` (first open set-up step, else first beacon row) and reports the editor canvas area (`.le-canvas`). Results of the density change: `openspec/changes/archive/2026-12-16-restructure-admin-workspace-density/measurements/RESULT.md`.
