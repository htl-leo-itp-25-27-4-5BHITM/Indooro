# Audit 03: Backend and store digitalization pipeline

Scope: store onboarding ("supermarket digitalization") across backend, admin-ui, scripts, docs and OpenSpec.
Basis: worktree `docs/engineering-program` (ancestor `origin/main` 61a3ab4d, 2026-12-05). Read-only on product code; nothing was executed except small Python/grep inventories. "Evidence" = file or symbol in the repo. Items not verified by running code are marked UNVERIFIED.

Path shorthand: `BE` = `backend/indooro_server/src/main/java/at/htl`, `BT` = `backend/indooro_server/src/test/java/at/htl`, `UI` = `admin-ui/src`.

---

## 0. Executive summary

1. The pipeline exists end to end and is proven locally: `scripts/ops/full_run/run_full_local.sh` + `BT/fullrun/StoreOnboardingFullRunIT.java` run create store, beacons, layout save/activate, readiness RED to GREEN, CSV error and good import, release, per-store search, against real Postgres (Flyway) and OpenSearch. The documented run (2026-11-07, `docs/pilot-readiness/kit/spar-markt/README.md`) is green 11/11 for a **synthetic** 800 m2 market (`generate_spar_markt.py`: 32 x 25 m, 120 shelves, 25 beacons, 205 products). No real store has been digitized with this pipeline.
2. The data model is a single JSON blob per store version (`layout_versions.layout_json`, jsonb) with the convention "1 cell = 1 m". There is **no scale field in the layout**, **no explicit walkable area**, **no aisle objects**, **no routing graph on the server**. Walkable = "everything not blocked by a non-beacon, non-entrance element", derived independently in three places (Swift `IndoorGraph.fromLayout`, Java `StoreReadinessEvaluator.blockedCells`, Python `scripts/beacon-planner/layout.py`, TS `editor/coverage.ts`), kept aligned only by tests and a shared-rule JSON.
3. Reachability (can a shopper walk from the entrance to each shelf, are all walkable cells connected) is **not checked on the server and not in the editor** (editor has only a 4-point geometric heuristic warning). The only real reachability function is `IndoorGraph.unreachableShelves` in Swift, called only under `#if DEBUG` (`BeaconManager.swift:1986-1990`) as a debug log line.
4. Beacon identity (uuid/major/minor) lives in **two places** (table `beacons`, copy inside each layout beacon element); beacon **coordinates live only in the layout element**. Consistency is only enforced after the fact by readiness (BLOCKING `BEACON_IDENTITY_MISMATCH` etc.); layout activation only checks that the referenced beacon is assigned to the store, not that uuid/major/minor in the layout equal the registry.
5. Placement planning exists as an offline Python tool (`scripts/beacon-planner`) + CSV import into the editor + a live coverage overlay in the editor. Floorplan underlay with two-point scale calibration exists (PNG/JPEG only; no PDF/SVG/DXF; underlay is not part of the layout JSON and not exposed to mobile).
6. Biggest manual/error hotspots: measuring and drawing the layout (no auto-trace, 1 m integer snapping), beacon identity chain (hardware config, registry, layout copy, placement), product-to-shelf data (real retailer data conversion still open), absence of reachability validation, and the unconfirmed coverage rule (US-31, hardware model not chosen).

---

## 1. Layout data model

### 1.1 JSON schema (as persisted and as served to mobile)

Top level (validator `BE/service/LayoutDocumentValidator.validate`, TS type `UI/editor/model.ts` `LayoutDocument`):

| Field | Type | Rule |
|---|---|---|
| `shopName` | string | optional on input; backend `normalizeLayout` fills with store name; `exportDate` filled with `Instant.now()` if missing |
| `gridSize` | `{width:number, height:number}` | required; each > 0 and <= 1000 (`MAX_GRID_DIMENSION`) |
| `elements` | array | required, <= 5000 elements; whole document <= 1 MiB |
| `exportDate` | ISO string | metadata, ignored for dirty detection in editor |
| other keys | any | preserved (`navigationMetadata` appears in `UI/editor/fixtures/store-layout.json`; `layoutId`, `savedAt` in legacy docs) |

Element (TS `LayoutElement`; Swift `Packages/IndooroKit/Sources/IndooroModels/LayoutData.swift`):

| Field | Meaning / constraints |
|---|---|
| `id` | number or string. Validator: optional, unique. **For activation** `validateMobileElementIds`: positive safe integer (Int64 decode in Swift). Editor generates 53-bit random numeric IDs (`newElementId`, `freshNumericId`); real data uses epoch-ms IDs (e.g. 1770804649417). |
| `type` | free string (<= 200 chars); no enum on the server. Editor palette (`UI/editor/LayoutEditor.tsx` `TYPES`): `shelf, counter, cooler, freezer, entrance, checkout, wall, poi, beacon, anchor`. Other strings seen in code: `exit, cashier, aisle, navigation-node` (only in delete-confirm list and `validation.ts` obstacle list, not creatable in the palette). |
| `x`, `y` | required finite numbers, 0..gridSize (server: `x<=width`, `y<=height`) |
| `width`, `height` | required > 0 for non-beacon types, `x+width <= gridWidth` (server uses unrotated box); beacons have none |
| `rotation` | optional degrees, finite; around element centre (documented in `StoreReadinessEvaluator` Javadoc), clockwise in y-down screen space (UNVERIFIED sign convention, not stated in the validator) |
| `accessAngle` | degrees 0..360 (editor validation `access-angle`); editor writes 90 for new non-beacon elements, 0 for beacons. **Decoded by Swift (`LayoutData.swift:60,162`) but no other reference in `IndooroKit/Sources` or `indooroApp`: not used by routing** (spec `Layout objects include routable access semantics` is therefore only a data field). |
| `label`, `category`, `meter` | text <= 200; `category` format `<code>/<section>` e.g. `520/1`; `meter` integer or null (must equal the section part) |
| `layoutCode` | optional on shelf: `^\d{1,4}/\d{1,3}/\d{1,2}/\d{1,2}$` and must start with `category + "/"` |
| `productPositions` | array of string/number, <= 500, unique (editor check only) |
| `color`, `locked` | display / edit lock |
| `anchorId` | `type=anchor` only; `[A-Z0-9-]{1,12}`, unique per layout (QR anchors) |
| beacon identity | `beaconId` (human code, e.g. `Indooro3`, `SPAR800-B01`), plus **two naming families**: `uuid`/`major`/`minor`/`identityKey` (editor, store mode) and `beaconUUID`/`beaconMajor`/`beaconMinor` (legacy hand-made, Swift test room, planner output). Validator and readiness accept both and reject contradictions (`validateBeacon`, `parseElement`). Editor also writes `beaconDbId` (registry UUID). `identityKey` = `<uuid32hex-lowercase>[:major:minor]` (`BeaconIdentityUtil`). |
| beacon extras | beacons carry `meter`/`category` like `undefined/3` in legacy and planner-generated elements (planner patch, `UI/editor/planImport.ts`); meaningless for routing |

Units and axes: `gridSize` is in "Rastereinheiten"; the **only** definition of scale is the convention 1 unit = 1 m (`docs/pilot-readiness/operations/LAYOUT_CONVENTIONS.md` section 1; planner help "1 Einheit = 1 m"). Origin top-left, x right, y down (SVG editor canvas; entrance at y=53 of 60 in `app/launch_supermarkt/SparSupermarkt_Posttrasse_layout.json` is at the bottom). Readiness warns `GRID_SIZE_IMPLAUSIBLE` outside 5..200 m per edge. **There is no metres/scale field in the layout JSON.** The spec requirement "Layout grid and scale are explicit" (`openspec/specs/store-layout-management/spec.md`) demands "real-world scale metadata", the implementation only has the convention plus the separate underlay `scale_m_per_px` (table `layout_underlays`, V15; image pixels to metres, never copied into the layout).

### 1.2 Storage and versioning

- Store layouts: Postgres table `layout_versions` (V1): `id uuid, store_id, version_no, layout_name, layout_json jsonb, status DRAFT|ACTIVE|ARCHIVED, change_note, created_by_role, created_by_label, activated_at, created_at, updated_at`; `UNIQUE(store_id, version_no)`; partial unique index `uk_store_active_layout (store_id) WHERE status='ACTIVE'`. Entity `BE/admin/entity/LayoutVersionEntity`.
- Every save creates a **new row** (`StoreLayoutAdminService.saveLayoutVersion`, `nextVersionNo`); there is no in-place draft update. `activate=true` (or `activate==null` with no active layout, legacy client behaviour) archives the old ACTIVE row and inserts the new one as ACTIVE; `activate=false` inserts a DRAFT. `POST .../versions/{id}/activate` can promote any version including ARCHIVED (rollback = re-activate old version). Store row is locked (`lockStore`) to serialize numbering.
- Who activates: `StoreLayoutAdminResource` roles admin/region-manager/store-manager with store scope (`adminAccessService.requireStoreAccess`). Audit entry per save/activate (`auditLogService.log("LAYOUT", ...)`).
- Validation on save (draft): `validate()` only (structure, bounds, unique ids/beaconIds/identities, beacon identity consistency, text lengths, meter). Validation on **activation** additionally: `validateMobileElementIds`, `validatePublishedShelfRouting` (category `^[1-9]\d{0,3}/[1-9]\d{0,2}$`, unique shelf address, meter/layoutCode consistency, shelf with product targets needs category), `validateAnchors`, `validateAssignedBeacons` (each layout beacon must reference a beacon actively assigned to this store by id/code/identityKey, else 400 "Layout-Beacon ist dieser Filiale nicht zugeordnet"). Drafts may therefore hold broken data; activation is the gate.
- No optimistic locking: `LayoutSaveRequest(layoutName, changeNote, activate, layout)` has no base version / `If-Match`. Two editors can create competing drafts; `getEditorContext` picks the newest draft if newer than ACTIVE. No retention/prune for store versions (only legacy OpenSearch history is pruned, `LayoutService.pruneLegacyVersions`).
- Max size per version 1 MiB, 5000 elements. Server does not validate rotated bounds against grid.

### 1.3 Mobile fetch and fallback

- `GET /api/mobile/stores/{storeId}/layout/current` (`MobileStoreResource`, public) returns `MobileDtos.MobileLayoutResponse{storeId, layoutId, source:"ACTIVE"|"DEFAULT", fallback:boolean, layout}` with strong ETag = SHA-256 of `layoutId`+`activatedAt` (`LayoutEtag.ofActiveLayout`), 304 on `If-None-Match`. 404 for unknown or non-ACTIVE stores.
- If a store has **no active version**, the response is `source=DEFAULT, fallback=true` with `DefaultLayoutProvider.forStore(store.name)` (bundled `default-layout.json`: 40 x 60, 55 elements: 48 shelf, 6 checkout, 1 entrance, i.e. a demo supermarket) and an ETag derived from store id/name/content hash. The setup checklist flags `fallback===true` with an active layout as "problem" (`UI/storeSetup.ts` `layoutStep`). The customer-visible risk of a new store showing the demo supermarket is mitigated only by the release gate (hidden from the market list) not by the layout endpoint, which still serves the fallback for unreleased stores.
- Store directory/discovery: `GET /api/mobile/stores` (active AND `released=true`), `/beacon-identities` (UUID list for ranging), `/by-beacon?uuid&major&minor` (does not check `released`).

### 1.4 Legacy global layout vs store layout

- Legacy: OpenSearch index (`opensearch.layout-index`), documents `current` + versions (`recordType`), `BE/resource/LayoutResource` (`GET /api/layout/current|history|versions/{id}` are `@PermitAll`; `POST /api/layout/current` admin only, marked `deprecated`). `LayoutService.getCurrentLayout` falls back to the bundled default. Same `LayoutDocumentValidator` (all four checks) runs on legacy save. Legacy admin editor still exists (`UI/LegacyEditorRoute.tsx`, `legacy-parity-map.json`, `editor` mode `"legacy"` vs `"store"`). Legacy beacon ids are `Indooro<n>` (editor `nextLegacyBeaconId`).
- Store layouts do not read the legacy index; the two systems coexist, no migration tool. Consequence: the iOS bundled/test-room layouts and the legacy format are the same schema, so a legacy export can be imported into a store editor (`parseImportedDocument`, "JSON importieren") but beacon elements then need registry assignment.

### 1.5 Answers to the specific questions

| Question | Answer | Evidence |
|---|---|---|
| Scale/metres field? | No. Convention 1 cell = 1 m only. Underlay has `scaleMPerPx` but outside the layout. | `LayoutDocumentValidator` (no scale), `V15__layout_underlay.sql`, `UI/editor/underlay.ts` |
| Walkable area explicit or derived? | Derived: all elements except `beacon`, `entrance` (Swift also excludes `anchor`) block cells `floor(x)..+ceil(width)`; rotated rectangles use real cell overlap in Swift/Python, **bounding box** in Java readiness (documented deviation). | `IndoorGraph.swift:449-500`, `StoreReadinessEvaluator.blockedCells` |
| Java vs Swift drift | Java readiness blocks `anchor` elements; Swift does not (QR anchors are floor markers). Java treats rotated shelves by bounding box. Minor, shifts walkable/low-coverage counts only. | `StoreReadinessEvaluator.blockedCells` vs `IndoorGraph.fromLayout` line ~454 |
| Aisles first-class? | No. `aisle` is not in the editor palette; aisle = the free cells. Spec requires "walkable aisles and access points" separate from blocked objects but only `accessAngle` (unused) exists. | `TYPES`, `LayoutData.swift` |
| Routing graph on server? | No. Graph is built client-side: Swift `IndoorGraph.fromLayout` + `LayoutGraphSnapshot`, customer web `META-INF/resources/customer/route.js`. Server has only the cell-blocking replica for coverage. | grep `fromLayout`, `customer/route.js` |
| Reachability check in editor/backend? | No true check. Editor: warning `routing-access` if none of 4 points 0.5 m from the shelf edges is free of shelf/wall/cashier obstacles (`hasGeometricShelfAccess`; text says it is "keine Aussage zur mobilen Routbarkeit"). Backend: nothing. iOS: `unreachableShelves` debug log only. Planner/readiness count walkable cells but never connectivity. | `UI/editor/validation.ts`, `BeaconManager.swift:1986` |

---

## 2. Beacon model

Entity `BE/admin/entity/BeaconEntity` (table `beacons`): `beacon_code` (unique, <= 60, case-insensitive unique index V18), `identity_key` (unique, <= 140), `uuid` (32 hex, V3 normalizes), `major`, `minor` (Integer, both or neither; 0..65535 check V18), `notes`, `status ACTIVE|ARCHIVED`, audit columns. **No TX power, no advertising interval, no battery date, no mounting height/position, no hardware model, no coordinates.** Those exist only as documentation fields in `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` step 5 (and `hardware/BEACON_STANDARD.md`, `ADMIN_BEACONS_EINTRAGEN.md`).

Assignments: `BeaconAssignmentEntity` (`beacon_assignments`: beacon, store, `assigned_at`, `released_at`, `is_active`), unique partial index `uk_beacon_active_assignment (beacon_id) WHERE is_active`. A beacon belongs to at most one store at a time; history is kept (`released_at`). `BeaconAdminService.assignBeacon` is idempotent for the same store, reassigns across stores (deactivates old row) subject to scope; archiving a beacon releases its assignment; archiving a store ends assignments (spec `Store archival ends active beacon assignments`).

API: `/api/beacons` list/free/create/bulk (`uuid`+`major` shared, per item `beaconCode`+`minor`)/get/update/archive/assign/release (`BeaconAdminResource`). Admin UI: `UI/BeaconsPage.tsx` (bulk create text format `Code,Minor`, duplicate identity check client-side, `assignBeaconsToStore` multi-assign, now bulk; the older README note "25 x Zuweisen einzeln" in `kit/spar-markt/README.md` predates this UNVERIFIED).

Identity validation: `BeaconAdminService.validateAndNormalizeIdentity`: uuid required, 32 hex after removing dashes, major/minor both or neither, `ensureIdentityKeyIsAvailable` (409 on duplicate), code duplicate 409. `updateBeacon` re-derives identity_key. Readiness additionally rejects the all-zero UUID (`BEACON_UUID_ALL_ZERO`), which the **planner and `planImport.ts` use as placeholder** (`PLACEHOLDER_BEACON_UUID`), so planner output must be re-identified before it can pass.

Where coordinates live: **only in layout beacon elements** (`x`,`y` in metres, z/height not modelled). The table has none, the editor writes a **copy** of uuid/major/minor/identityKey/`beaconDbId` into the element when a registered beacon is placed (`createAtWorld`, auto-picks the first free assigned beacon). Consistency mechanisms:

| Mechanism | What it covers | Gap |
|---|---|---|
| `LayoutDocumentValidator.validateBeacon` | internal consistency of one element, unique beaconId and identity across elements | does not look at the registry |
| `StoreLayoutAdminService.validateAssignedBeacons` (activation) | referenced beacon actively assigned to the store (match on registry id, code or identityKey) | does not compare uuid/major/minor values; unassigned beacon blocks activation, drift does not |
| Readiness `checkBeaconConsistency` | all-zero UUID, missing major/minor, duplicate identity in registry and in layout, layout beacon not registered, `BEACON_IDENTITY_MISMATCH` (same reference, other identity) | report only; nothing is auto-synced |
| `updateBeacon` | changes identity in registry | does not touch any layout; stale identity in existing layout versions remains until re-saved |
| Editor `validateLayout` | `beacon-unassigned`, `beacon-duplicate`, `beacon-foreign`, `beacon-unused` | client-side only |

Mobile detection side: `MobileStoreService.resolveBeacon` maps uuid(+major/minor) to an active beacon with an active store assignment (exact identity first, then UUID-only registration, 409 if ambiguous). The app also needs the layout beacon coordinates, so identity must match in **both** the registry and the layout, otherwise ranging works but position solve has no coordinates (or vice versa).

---

## 3. Readiness service

Code: `BE/admin/readiness/StoreReadinessEvaluator` (pure, no CDI), `StoreReadinessService` (loads data), `StoreProductSource` (store-scoped products, cap + `truncated`), `CoverageRule` + `src/main/resources/readiness/coverage-rule.json` (shared with planner), `ShelfMatching`. REST: `GET /api/stores/{storeId}/readiness?radius=` (`StoreReadinessResource`, roles admin/region-manager/store-manager with scope; radius 0.5..30 else 400; catalog down gives 503).

Response `ReadinessReport`: `storeId, layoutId, layoutVersionNo, radius, status RED|YELLOW|GREEN, blockingCount, warningCount, counts{shelves, entrances, products, placedBeacons, assignedBeacons, walkableCells, lowCoverageCells, skippedGlobalProducts}, findings[{severity BLOCKING|WARNING, code, message, elementId, productId, layoutCode, beaconCode}], profile, coverageComputed, minBeaconsPerCell, maxLowCoverageShare`. Status RED if any BLOCKING, else YELLOW if any warning, else GREEN. **Only two severities (BLOCKING, WARNING); there is no INFO.** Blocking findings sorted first.

Every check:

| Code | Severity | Condition |
|---|---|---|
| `NO_ACTIVE_LAYOUT` | BLOCKING | no ACTIVE version (early return) |
| `GRID_SIZE_IMPLAUSIBLE` | WARNING | width or height outside 5..200 |
| `ENTRANCE_COUNT` | BLOCKING | entrance count != 1 |
| `NO_SHELVES` | BLOCKING | no element with `category` base (non-beacon, non-entrance) |
| `NO_STORE_PRODUCTS` | BLOCKING | no product with this store's `storeCode`/`storeId` (global catalog ignored; `skippedGlobalProducts` reported) |
| `NO_BEACONS` | BLOCKING | no layout beacon with complete uuid+major+minor |
| `PRODUCT_LIMIT_REACHED` | WARNING | product loader hit its safety cap |
| `DUPLICATE_PRODUCT_ID` | WARNING | same id twice in the loaded list |
| `PRODUCT_NO_SHELF` | BLOCKING | product `layoutCode` matches no shelf (category base exact + meter, mirror of Swift `matchesProductLayoutCode`) |
| `TARGET_SHELF_WITHOUT_LABEL` | BLOCKING | shelf hit by a product but no label |
| `SHELF_WITHOUT_PRODUCTS` | WARNING | shelf with no product (only when the store has products) |
| `BEACON_WITHOUT_IDENTITY` | WARNING | placed beacon without full identity |
| `BEACON_UUID_ALL_ZERO` | BLOCKING | registered or layout beacon with all-zero UUID |
| `BEACON_MAJOR_MINOR_MISSING` | BLOCKING | registered beacon without major or minor |
| `BEACON_IDENTITY_DUPLICATE` | BLOCKING | duplicate identity among registered or among layout beacons |
| `BEACON_IDENTITY_MISMATCH` | BLOCKING | layout beacon references a registered beacon with a different identity |
| `LAYOUT_BEACON_NOT_REGISTERED` | BLOCKING | layout identity not in the store's registry |
| `BEACON_ASSIGNED_NOT_PLACED` | WARNING | assigned beacon not placed in layout |
| `COVERAGE_NOT_COMPUTED` | WARNING | grid missing, < 1 m, or > `MAX_COVERAGE_CELLS` |
| `LOW_BEACON_COVERAGE` | WARNING | more than `maxLowCoverageShare` (5 %) of walkable cells have fewer than `minBeaconsPerCell` (3) beacons within radius (default 8 m; profile `testroom` 10 m) |

Tests (counts of `@Test`): `StoreReadinessEvaluatorTest` 48, `CoverageRuleTest` 14, `ShelfMatchingTest` 9, `StoreProductSourceTest` 5, `StoreReadinessServiceProfileTest` 5, `StoreReadinessResourceTest` 11, `StoreAdminServiceReadinessProfileTest`; admin-ui: `UI/readiness.ts`, `ReadinessPage.tsx` (radius field, Markdown export), browser `readiness.spec.ts`; Python mirror `scripts/beacon-planner/coverage.readiness_report` with parity test vs the Java numbers (20 x 20 m, 9 beacons: 136/400 at 8 m, 8/400 at 10 m); full-run IT asserts RED then GREEN.

NOT checked (confirmed by absence in `StoreReadinessEvaluator`):

- Reachability / connected walkable components / entrance-to-shelf path: absent. A shelf walled in, a blocked aisle or an entrance that opens into a wall passes GREEN.
- Beacon coverage is a pure radius count (circle of r metres, `countBeaconCoverage`) without walls, shelves, attenuation, HDOP/geometry, or mounting height. The planner's HDOP <= 2.5 criterion applies only inside the planner (`PLANNER.md`).
- Product to shelf validity beyond shelf-level: only `category`/`meter` of the layoutCode are matched; `fach` and `reihe` are never checked against anything; shelves with a matching category but wrong physical side are not detected; product price/name sanity not checked.
- Layout version conflicts / drift: not checked (readiness evaluates only the ACTIVE version; a newer DRAFT is ignored).
- Scale plausibility beyond grid edge 5..200 m (no check of shelf sizes, aisle widths, element sizes, entrance size).
- Underlay calibration state: not checked (`scaleMPerPx` null is invisible to readiness).
- Beacon count adequacy vs area, TX power, battery, mount height: no data.
- Elements overlapping, out of bounds with rotation, duplicate shelf address: editor/activation checks, not readiness.
- Search-index health for the store: not in readiness (it is a separate step in the setup checklist, `UI/storeSetup.ts` `searchStep`).
- Readiness does not gate release (`StoreAdminService.setReleased` only requires an ACTIVE store, admin role).

Setup checklist (`UI/storeSetup.ts`, `StoreSetupSection.tsx`): 7 derived steps `store, layout, shelves, beacons, catalog, search, readiness` with status `done|open|problem|unknown`; pure function over readiness, mobile `fallback`, store product count, one live search by the first product. Link to guide `MARKT_EINRICHTEN.md`. Open task 4.2 (human check on `SPAR-Leonding-002`).

---

## 4. Product data and CSV import

### 4.1 OpenSearch document (index mapping `src/main/resources/opensearch/products-index.json`, model `BE/model/Product`)

Fields: `id` (integer), `name` (text, German analyzers `de_name`, subfields `keyword`, `prefix`, `parts`; synonyms `synonyms_de.txt`), `price` (double), `layoutCode` (keyword), `storeId` (keyword), `storeCode` (keyword). Document id = `<storeCode>:<id>` (`OpenSearchService.documentId`); legacy docs without store use plain `<id>`.

### 4.2 Store scoping state (`add-store-scoped-catalog`, 9/10, open 4.2 = LeoCloud rehearsal)

- Writes via `POST /api/admin/products/bulk?storeId|storeCode` (`AdminProductResource.bulkImport`, roles admin/region-manager/store-manager, store scope via `requireStoreAccess`) and legacy `POST /api/products/bulk` (admin; items may name their own store; `ProductBulkService.write`). Max 500 per request; a conflicting item store becomes a `failed` row; transport failure marks rows `unknown` and returns 503; optional `Idempotency-Key` header (1..100 chars `[A-Za-z0-9._-]`): same key+body+store replays the stored result (`Idempotent-Replay: true`), different body/store gives 409; cache is in-memory, single replica (`BulkIdempotencyCache`). Audit entry `PRODUCT_CATALOG/BULK_IMPORT`.
- Reads: `GET /api/products(/search)` scoped by `storeCode`; without a store, results exclude store-bound documents; optional default store `indooro.catalog.default-store-code` (`CATALOG_DEFAULT_STORE_CODE`, `ProductResource:64`). iOS now sends `storeCode` (`ProductSearchStore.swift:51`), so the 2026-10-17 task note "iOS sends no storeCode" in `tasks.md` 4.3 is stale.
- Migration of legacy global docs: `scripts/ops/migrate_products_to_store.py` (dry run, 34 KB) + `CATALOG_MIGRATION.md`; single-product save/delete of legacy docs is blocked with 409 until migrated (`kit/spar-markt/README.md`).
- Tests: `AdminProductBulkTest` (33), `AdminProductStoreScopeTest`, `OpenSearchStoreScopeTest`, `StoreIsolationOpenSearchIntegrationTest` (real OpenSearch, fails in CI if missing), `ProductWriteVisibilityIntegrationTest`.

### 4.3 Import paths

| Path | Entry | Details |
|---|---|---|
| Admin UI CSV import (primary) | `UI/ProductCsvImport.tsx` / `CatalogImport.tsx` -> `catalogCsv.ts` (RFC-4180, BOM, delimiter detect, Windows-1252 fallback), `catalogSheet.ts` `reviewSheet`, `catalogImportRunner.ts` -> `POST /api/admin/products/bulk?storeCode=...` | Columns (aliases in `COLUMN_ALIASES`): `id` (opt), `marke`/`name`/`menge` (joined to name, <= 180 chars), `kategorie` (1-4 digits), `meter` (1-3), `fach` (1-2), `reihe` (1-2), `preis` (opt in CSV but **mandatory to import**: `PRICE_MISSING_MESSAGE`; backend `validateProduct` also requires price >= 0), `regal_label` (opt). Required: `name, kategorie, meter, fach, reihe`. Blocks of 100 (`DEFAULT_BATCH_SIZE`, max 500), one `Idempotency-Key` per block. |
| Offline converter | `scripts/pilot-data/csv_to_ndjson.py` (stdlib, 19 KB, 19 KB tests) | Same rules against a layout JSON; **all errors reported, no output file on any error**; formats ndjson/array/bulk-pairs; `--store-id --store-code` required; auto ids from `--id-start`. Exit 0/1/2. Fixtures: `bad-fach, bad-reihe, comma-delimited, duplicate-id, empty-name, excel-bom, unknown-shelf, valid` + `layout-mini.json`. |
| Store catalog lift | `scripts/ops/load_store_catalog.py` | moves products without store into a store as CSV, then verifies each id live |
| Bulk beacons | Beacons page / `/api/beacons/bulk` | not products |
| PDF "Belegplan" | `POST /api/convert/pdf-to-json` (`ImportResource`, admin) -> `PdfImportService.parsePdf` (PDFBox text layer, <= 10 MB, <= 50 pages, regex `BELEGPLAN: KATEGORIE n - METER m` + lines `B<n>-P<n> <id> <name> <cat>/<meter>/<fach>/<reihe>`) | returns `ProductJson(id, name, layoutCode)` only: **no price, no store**, no persistence, no admin-UI caller found (grep of `admin-ui/src` and served resources for `pdf-to-json`: none). Output cannot be sent to the bulk endpoint without adding prices and store. Spec `pdf-catalog-import` classifies persistence as "planned". |

### 4.4 Validation, errors, duplicates, re-import

- Error reporting in UI: per-row, per-field errors with CSV line number (`RowError{line, field, message}`), commit locked while errors exist; unknown shelf message `Kein Regal <kategorie>/<meter> im aktiven Layout.`; `regal_label` mismatch lists layout labels. Backend rows: `saved|failed|unknown` with reason. Full-run IT asserts the exact two documented errors and 0 products stored afterwards.
- Duplicate handling: duplicate `id` inside the file = row error; same id in the store = **overwrite** (document id `<storeCode>:<id>`), listed in `review.overwrites`; auto IDs skip file ids and existing store ids (`existingIds`, reads up to 10,000 products, above that the import is blocked, `MAX_EXISTING_ID_PAGES`).
- Idempotency: re-importing a file **with explicit ids** is idempotent (upsert). Re-importing without ids creates **new products with new auto ids** (duplicates). There is no "delete missing" / replace-catalog semantic, no import batch id, no rollback (documented as unverified caveat in `scripts/pilot-data/README.md`; single delete exists: `DELETE /api/admin/products/{id}`).
- Within a store `id` must be unique (`ProductBulkService.write` rejects duplicate document ids with 400 for the whole request).
- Only 4 integers as layoutCode: `kategorie/meter/fach/reihe` (e.g. `520/1/2/1`); `fach` counted from the bottom, `reihe` from the left when facing the shelf (`LAYOUT_CONVENTIONS.md` section 4). Mapping to shelf: shelf `category` = `<kategorie>/<meter>` (`ShelfMatching`: base exact, meter from element or category; shelf without meter matches any meter). **Existence check of the shelf in the layout happens in the UI/CLI at import time (against the ACTIVE layout from `editor-context`) and in readiness (`PRODUCT_NO_SHELF`); the backend bulk endpoint itself does not check the layoutCode against any layout.** `fach`/`reihe` have no representation in the layout geometry (shelf = one rectangle; `productPositions` is a free list, not validated against products).
- Real retailer data (`backend/indooro_server/regalplan_export.csv/json`, `belegplan*.json`, `Belegplan_ocr.pdf`) conversion is open: `prepare-pilot-store-operations` tasks 3.6, 5.2 (permission/provenance of `SparSupermarkt_Posttrasse` data unknown, human).

---

## 5. Layout editor capabilities (admin-ui)

Files: `UI/editor/LayoutEditor.tsx` (557 lines), `model.ts` (command reducer), `validation.ts`, `geometry.ts`, `metadata.ts`, `underlay.ts`+`UnderlayPanel.tsx`, `coverage.ts` (+worker, `useCoverageOverlay`, `CoveragePanel`), `planImport.ts`, `MobileCurrentPreview.tsx`, `anchors.ts`/`AnchorPrintPage.tsx`/`qr.ts`.

| Capability | State | Evidence |
|---|---|---|
| Element types | shelf, counter, cooler, freezer, entrance, checkout, wall, poi, beacon, anchor (QR); default sizes per type | `TYPES` |
| Snapping | Toggle; when on, drawn width/height snap to integer metres (min 1); command step 1 (`applyCommand(..., 1, snapping)`); beacons placed by click at free coordinates. No 0.5 m or angle snap, no alignment guides. | lines 81, 261, 309-337 |
| Grid | gridSize editable, show-grid toggle, zoom (wheel, pan tool/space/middle mouse), fit | `zoomAt`, `fitViewport` |
| Templates | Only three size presets (15x20, 40x60, 60x80 m "Kleiner/Mittlerer/Großer Laden"); no element templates | `TEMPLATES` |
| Copy/paste | Duplicate (Ctrl+D, button) only; no clipboard copy/paste, no multi-select | keyDown handler |
| Undo/redo | yes, history 80 steps, Ctrl+Z / Ctrl+Y | `model.ts` `MAX_HISTORY` |
| Rotation | free degrees in inspector, "90 deg drehen", rotate gesture | `rotate90`, gesture `rotate` |
| Keyboard | arrows move selection, keyboard placement point (create tool + arrows + Enter), Delete, Esc, V (select); browser specs `editor-keyboard-matrix`, `editor-accessibility`, `editor-global-accessibility` | LayoutEditor keyDown |
| Beacon placement | Click places the first free assigned beacon of the store and copies identity into the element; inspector can reassign; legacy mode numbers `Indooro<n>`; planner CSV import (`PlanImportBlock`, header `minor,x_m,y_m,mount,notes`, <= 500 rows, minors 1..65535, out-of-grid is an error, placeholder uuid 0000..., major 1, id `Indooro<minor>`) | `createAtWorld`, `planImport.ts` |
| Coverage overlay | Live per-cell count (default radius 8 m, rule from `coverage-rule.json` mirrored), % under k; vectors shared with planner (`scripts/beacon-planner/export_vectors.py`, `fixtures/vectors.json`) | `coverage.ts`, `coverage.test.ts` |
| Floorplan underlay | PNG/JPEG <= 10 MB, down-scaled to <= 4000 px client side, stored per store in `layout_underlays` (BYTEA, one per store), two-point calibration dialog (click two image points or type pixel coords + real distance gives `scaleMPerPx`, optional horizontal alignment), offset, rotation, opacity, lock. **No PDF, SVG, DXF; hint text says to export PDF pages as image first. No auto-tracing; no vectorisation.** Backend PUT/GET/DELETE `/api/stores/{id}/layout/underlay`, magic-byte check, audit. Underlay is not part of layout versions (not versioned, not in layout JSON, not served to mobile). | `underlay.ts`, `UnderlayPanel.tsx`, `LayoutUnderlayService`, V15 |
| Calibration | Two-point scale tool for the image only; it does not rescale the grid, the grid stays 1 unit = 1 m by definition | `calibratedScale` |
| Validation hints | `validateLayout`: grid, empty, element-limit, entrance present, mobile-id, duplicate ids, anchor format/duplicate, bounds (with rotation via `elementBounds`), dimension, metadata missing (warning), shelf-target-address, access-angle, layout-code format, shelf-target-mismatch, product-positions, shelf-category/section/address-duplicate, beacon-unassigned/duplicate/foreign/unused, routing-access (warning, heuristic), overlap (warning). Publish prompt lists open warnings. | `validation.ts` |
| Save model | Draft save, publish (activate), JSON export/import (5 MB), `beforeunload` guard, confirm on deleting critical element, mobile preview of current layout (`MobileCurrentPreview`, `fallback` visible) | LayoutEditor |
| Missing | multi-select, group move, clipboard, align/distribute, snap to other elements, measuring tool, aisle drawing, path/route preview (editor shows no route), reachability check, element library (typical shelf modules), scale bar, import from PDF/CAD/vector | absence in `LayoutEditor.tsx` |

Tests: `src/editor/*.test.ts` (node test runner: editor 23, edge cases 31, coverage 8+8, planImport 12, anchors 6, legacy parity 7, fixture-compat 4, underlay 2, contracts 2) plus Playwright specs `admin-ui/tests/browser/editor*.spec.ts` (accessibility, canvas edge cases, controls parity, coverage, gap closure, global a11y, keyboard matrix, plan import, roles, route, states, underlay, legacy), visual baselines under `tests/browser/visual`, `scripts/verify-swift-layout-decode.mjs` and `verify-swift-shelf-routing.mjs` (admin-ui-to-Swift decode parity).

---

## 6. The 15-step onboarding walk

Effort numbers come from the repo docs (`STORE_DATA_ENTRY.md`, `05_PILOT_IMPLEMENTATION.md`); they are plans, not measurements of a real run.

| # | Step | What exists | Manual effort | Error sources | Gap |
|---|---|---|---|---|---|
| 1 | Create store | UI `StoreCreatePage.tsx`, `POST /api/stores`, unique `storeCode`, new store `released=false`, coverage profile selectable (admin edit) | minutes | wrong storeCode (immutable key for catalog docs), region choice | none significant; storeCode rename would orphan product `storeCode` |
| 2 | Capture floor plan | Doc only (`STORE_DATA_ENTRY` step 1: measure entrance, aisles, shelves, checkouts; 3 to 4 h, 2 persons, +/- 0.5 m); photos only with permission; plan image optional (underlay) | high | measurement error, no CAD/PDF ingestion, permissions/privacy (plans not in repo) | no tool to ingest a store plan (PDF/CAD/photo); underlay only PNG/JPEG |
| 3 | Define coordinate system + scale | Convention 1 cell = 1 m, origin top-left (docs, editor grid); underlay 2-point calibration | low-medium | inconsistent origin/axes between survey and editor; no scale field in layout | no explicit scale/origin/orientation metadata; no north/entrance reference; calibration not tied to layout |
| 4 | Walkable area | Implicit (free cells) | none | everything not drawn is walkable, incl. outside the store, columns, display stands, dead corners | no walkable-area polygon, no outer boundary/wall requirement; readiness counts cells in the whole grid rectangle |
| 5 | Shelves + obstacles | Editor palette, integer snapping, category/meter/label inspector, `assignShelfSections`, label convention `Gang n · links|rechts · Warengruppe` | high (120 shelves in the synthetic market; real market not done) | manual drawing, 1 m snapping vs real shelf modules, labels, duplicate `category` (editor error `shelf-address-duplicate`), left/right convention still open (LAYOUT_CONVENTIONS section 3) | no import from planogram/retailer shelf plan; no templates; no module length modelling (one rectangle per shelf) |
| 6 | Routing structure | Derived client-side only; entrance element required (`ENTRANCE_COUNT`); `accessAngle` stored but unused | none by user | blocked aisles, shelf rows touching walls, entrance blocked, narrow gaps (< 1 cell) make parts unreachable and nobody is told | no routing graph on server, no reachability check, no preview of routes in editor |
| 7 | Plan beacon positions | `scripts/beacon-planner/plan.py` (greedy, deterministic, exit codes), outputs `beacons-plan.csv`, `coverage.svg`, `layout-with-beacons.json`; editor imports CSV; coverage overlay; docs `hardware/PLANNER.md` (demo 40x60: 73 beacons at r=8 m, k=3; 42 at r=10 m) | medium (run CLI, import, adjust) | rule unconfirmed (US-31), radius model without attenuation, hardware model not chosen, planner is not in admin UI, planner assumes mounting at shelf tops/walls | no field validation of the model; no real recording exists in the repo (FACTS) |
| 8 | Configure + assign beacons | Beacons page bulk create (`Code,Minor` lines, shared UUID+major), multi-assign, `BEACON_STANDARD.md`, `CONFIGURE_BEACON.md`, nRF Connect read-out | high per beacon (physical config, labelling, mounting, 25 beacons in the synthetic market) | typo in uuid/major/minor, planner placeholder uuid left in place, beacon code vs `Indooro<minor>` naming, identity copied to layout and later drifting | TX power/interval/battery/mount height not stored; no hardware model; identity duplication |
| 9 | Place beacons in layout | Editor click placement with automatic identity copy; plan CSV import | medium | beacon placed at wrong coordinate (survey +/- 0.5 m), not 1:1 with physical mounting, can place only already assigned beacons | coordinates in layout only, no cross-check with measurement record (`STORE_ONBOARDING_CHECKLIST` step 6 is a paper table) |
| 10 | Import products | Admin CSV import, converter script, PDF utility (no UI) | 4 to 8 h for 100 to 200 products (STORE_DATA_ENTRY step 4) | retailer data format, encoding (handled), missing prices, shelf mismatch, duplicates, id strategy | real retailer export conversion not done (open 3.6, 5.2); PDF path incomplete (no price, no persist, no UI) |
| 11 | Map products to shelves | layoutCode = `kategorie/meter/fach/reihe`; matching in UI, CLI, readiness | part of 10 | category numbering must match layout `category` exactly; `regal_label` disambiguation | fach/reihe unverifiable against geometry; backend does not check layoutCode vs layout |
| 12 | Navigation targets | Implicit: route target = shelf centre projected to nearest graph node (Swift); `productPositions` free list | none | unreachable shelf centre, shelf against wall | access side (`accessAngle`) unused; no per-product target point |
| 13 | Validate | Editor `validateLayout`, activation validators, readiness page (20 codes), setup checklist (7 steps), `pilot_smoke.py`, `smoke_check.sh` | low | green readiness only means "technically configured" (`full_run/README.md`) | no reachability, no geometry-aware coverage, no accuracy estimate |
| 14 | Test + release | App-side field test (Sprint #195, docs `SESSION_RUN_SHEET.md`); release = admin button `PATCH /api/stores/{id}/release`, hides/shows store in market list only | field time | release is manual, independent of readiness; unreleased store still serves layout/by-beacon | no gate tying release to GREEN; human step 4.2 of `add-store-release-gate` open |
| 15 | Manage changes in operation | New layout version per save, activate/rollback by re-activation, ETag, audit log, readiness re-run, search index tools (`SearchIndexPage`), backup/restore scripts | per change | concurrent editors (no base-version check), re-identity of a beacon not propagated to layout, re-import duplicates without ids, no catalog diff/delete-missing, no layout diff view | no change impact analysis, no version compare, no scheduled re-validation |

### 6.1 Top 5 effort/error hotspots

1. **Measuring and drawing the layout (steps 2, 3, 5).** 3 to 4 h survey for two people plus manual editor work; editor has integer 1 m snapping only, no CAD/PDF/vector import (`underlay.ts` error text), 120 shelves in the synthetic market illustrate the size; shelf labels and the left/right convention are still an open decision (`LAYOUT_CONVENTIONS.md` section 3). Errors become visible only in the field.
2. **No reachability or connectivity validation (steps 4, 6, 12, 13).** Walkable area is implicit and cannot be inspected; readiness GREEN does not imply a route exists; the only check is the Swift debug log (`BeaconManager.swift:1986`) and an editor heuristic that explicitly disclaims routability (`validation.ts`). A single misplaced 1-cell gap silently breaks navigation to a shelf.
3. **Beacon identity chain (steps 7 to 9, 15).** Same identity in hardware config, `beacons` table, and each layout beacon element; coordinates only in the layout; planner and plan import use the placeholder all-zero UUID (blocked by readiness `BEACON_UUID_ALL_ZERO`); activation does not compare identities; `updateBeacon` does not touch layouts. Doc `STORE_DATA_ENTRY` says one measurement record per beacon incl. TX power/interval/battery, none of which has a data model. The full-run README itself records the trap: importing a layout JSON with only codes gives `NO_BEACONS` until the identity is confirmed in the editor.
4. **Product data acquisition and mapping (steps 10, 11).** 4 to 8 h for 100 to 200 products by doc estimate; the real retailer export (`regalplan_export.csv`, Belegplan PDFs) is not yet converted (open tasks 3.6/5.2, provenance unknown); PDF path yields no price and no persistence and has no UI; re-import without ids duplicates; no delete-missing or rollback; `fach`/`reihe` unverifiable. Layout-code existence is checked in UI/CLI/readiness but not by the bulk endpoint.
5. **Unvalidated coverage rule and beacon count (steps 7, 13).** Radius-count model (r 8 m, k 3, 5 %) is a team default pending US-31; planner gives 73 beacons for the 40 x 60 demo at r=8 m and 42 at r=10 m (`PLANNER.md`), i.e. a 70 % swing from one parameter; no real beacon recording exists in the repo (FACTS), hardware model not chosen (`STORE_DATA_ENTRY` note). Cost and effort of step 8 scale directly with this number.

Honourable mentions: concurrent layout editing without base version; release not coupled to readiness; stale docs (`STORE_DATA_ENTRY.md` still says `BEACON_STANDARD.md` does not exist while `docs/pilot-readiness/hardware/BEACON_STANDARD.md` exists; `tasks.md` 4.3 of `add-store-scoped-catalog` says iOS sends no storeCode but `ProductSearchStore.swift:51` does).

---

## 7. Existing layouts in the repo

All parse as the same top-level schema (`shopName`, `gridSize`, `elements`, optional `exportDate`). They differ in element field families (see table). Counts computed with a one-off Python inventory.

| Path | Grid (m) | Elements | Notes |
|---|---|---|---|
| `swift/indooro-EinkaeuferFinal/indooroApp/Resources/layout.json` (iOS "Test-Raum", bundled) | 4 x 7 | 9: 4 beacon, 1 shelf, 4 counter | legacy beacon fields `beaconUUID` zeros, major 1, minor 1..4, no entrance; beacon at `y=7` on the edge; category `undefined/3` |
| `swift/indooro-EinkaeuferFinal/docs/legacy-layouts/` `layout-klass.json`, `layout-klasse(reverse).json`, `layout4*7.json`, `layout_newwer room.json`, `layout_old_raum.json` | 7 x 5 (4 files), 7 x 4 | 4 to 5 each, beacons only (+1 shelf in `layout4*7`) | early classroom tests, no width/height on beacons, no entrance |
| `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json` (also `tools/beacon-lab/samples/…`, `tools/beacon-lab/src/data/fixtures/synthetic-layout-testraum.json`) | 12 x 10 | 13: 8 shelf, 1 entrance, 4 beacon | synthetic Testraum for lab/replay, legacy `beaconUUID/Major/Minor` |
| `scripts/field/fixtures/synthetic/layout-spar-leonding-002.json` | 5 x 9 | 13: 8 shelf, 1 entrance, 4 beacon | synthetic field fixture for store `SPAR-Leonding-002` |
| `docs/pilot-readiness/kit/demo/demo-layout.json` (also `tools/beacon-lab/src/data/fixtures/demo-layout.json`) | 6 x 10 | 11: 6 shelf, 1 entrance, 4 beacon | demo kit, `beaconId` codes only (no identity), `productPositions` |
| `docs/pilot-readiness/kit/spar-markt/spar-markt-layout.json` | 32 x 25 | 151: 120 shelf, 5 wall, 1 entrance, 25 beacon | synthetic 800 m2 market from `generate_spar_markt.py`, beacons with uuid/major 800/minor/identityKey, shelf labels `Wurst SB 1`, category `210/1` |
| `app/launch_supermarkt/SparSupermarkt_Posttrasse_layout.json` | 40 x 60 | 57: 50 shelf, 6 checkout, 1 entrance | hand-drawn real store layout (Eurospar Poststrasse style), no beacons, epoch-ms ids; provenance/permission open (task 5.2) |
| `app/launch_supermarkt/realsupermarkt.json` | 40 x 60 | 23: 14 shelf, 2 cooler, 2 freezer, 3 checkout, 1 counter, 1 entrance | earlier draft |
| `backend/indooro_server/src/main/resources/default-layout.json` (served as fallback) and `swift/.../Fixtures/Layouts/layout-demosupermarkt.json` + copies in `IndooroTestSupport`, `IndooroNavigationTests`, `Tests/IndooroNavigationCoreTests`, `swift/indooro-/…` | 40 x 60 | 55: 48 shelf, 6 checkout, 1 entrance | "demo supermarket", no beacons; planner reference (73 beacons) |
| `swift/indooro-EinkaeuferFinal/Fixtures/store-layout-current.json` and `IndooroTestSupport/Resources/store-layout-current.json` | 40 x 60 | 48 (38 shelf, 6 checkout, 1 entrance, 3 beacon) wrapped in the mobile response (`storeId, layoutId, source, fallback, layout`) | a real store export ("Eurospar Poststraße", 2026-05-05) incl. one beacon with `major/minor: null` (uuid-only identity) |
| `swift/.../Fixtures/store-layout-rotated-shelf-no-label.json` | 40 x 60 | 4: 2 shelf (one rotated 45 deg, one without label), 1 entrance, 1 beacon | readiness/label edge case |
| `swift/.../Fixtures/ui-test-store/layout.json`, `layout-2.json`; `IndooroNavigationTests/Resources/store-layout-with-anchors.json` | 24 x 14 and 20 x 12 | 9 / 8 / 5 incl. 1 to 2 `anchor` | UI-test fixtures and QR anchors |
| `scripts/pilot-data/fixtures/layout-mini.json` | 20 x 20 | 5: 4 shelf, 1 entrance | converter fixture |
| `admin-ui/src/editor/fixtures/store-layout.json`, `admin-ui/src/fixtures/catalog/layout.json` | 40 x 60, 40 x 40 | 3, 6 | editor and catalog test fixtures (with `navigationMetadata` in the first) |
| `indooro-ad-v2/src/data/store-layout.json` | n/a | different schema (`unit`, `bounds`, `shelves`, ...) | marketing film data, not the Indooro layout schema |

Same schema? Yes for all except `indooro-ad-v2`. Within the family there are two beacon identity spellings (`beaconUUID/beaconMajor/beaconMinor` vs `uuid/major/minor/identityKey`), optional fields (`rotation`, `accessAngle`, `locked`, `color`), and legacy test-room documents with beacons only. `docs/pilot-readiness/evidence/store-readiness/api-readiness-demo-*.json` are readiness reports, not layouts.

---

## 8. Status classification

Legend: 1 fully implemented and proven, 2 implemented but undertested, 3 partial, 4 spec only, 5 prototype, 6 planned, 7 defective, 8 superseded, 9 not needed.

| Feature | Class | Rationale / evidence |
|---|---|---|
| Store CRUD (create, update, archive, scope, audit, coordinates, profile) | 1 | `StoreAdminService` + `StoreAdminServiceTest`, `StoreAdminResource`, UI `StoreCreatePage`/`StoresPage`/`StoreDetailPage`, browser specs `store-create`, `store-detail`; full-run IT; live use on LeoCloud |
| Layout editor (store mode) | 2 | Rich (37+ unit tests, ~25 Playwright specs, a11y, visual) and proven locally in full run, but missing multi-select/clipboard/templates, and no real-store drawing exercised; `rebuild-admin-platform` 34/39 still has human parity evidence open |
| Layout versioning (draft/active/archived, rollback by re-activate, ETag) | 1 for storage and activation (`StoreLayoutDraftLifecycleTest`, `MobileLayoutEtagServiceTest`, `LayoutDocumentValidatorTest`, full-run IT); concurrency control absent (no base version) | note limitation: no optimistic locking, no retention, no diff |
| Beacon management (registry CRUD, identity validation, bulk, archive) | 1 | `BeaconAdminService`, `BeaconAdminServiceListTest`, `MobileStoreBeaconResolutionTest`, `beacons.spec.ts`; hardware attributes (TX, interval, battery, coordinates) absent by design |
| Beacon assignment (one active store per beacon, history, multi-assign) | 1 | partial unique index `uk_beacon_active_assignment`, `BeaconAdminService.assignBeacon`, UI `assignBeaconsToStore`; consistency with layout identity is only reported (readiness), so 2 for the cross-source consistency part |
| CSV import (admin UI + converter + bulk endpoint, idempotency key, row report) | 1 for mechanics (`catalogSheet.test`, `catalogImportRunner.test`, `AdminProductBulkTest` 33, `test_csv_to_ndjson.py`, full-run IT); 2 for real retailer data (never run on real export, open 3.6/5.2) and re-import semantics (no delete-missing, auto-id duplicates) | |
| PDF import (Belegplan -> JSON) | 3 | `ImportResource`, `PdfImportService` with bounds tests; JSON utility only: no price/store, no persistence, no UI; spec `pdf-catalog-import` itself says persistence is planned |
| Store-scoped search/catalog | 1 | `StoreIsolationOpenSearchIntegrationTest` (real OpenSearch in CI), `OpenSearchStoreScopeTest`, full-run search probes; open: LeoCloud migration rehearsal (task 4.2), default-store fallback remains for old clients |
| Readiness | 2 | 48 evaluator tests + parity with planner; but model is partial (no reachability, radius-only coverage); thresholds unconfirmed (US-31); not validated against a real store |
| Setup checklist | 2 | `storeSetup.ts` pure + tests + `store-setup.spec.ts`; human check on a real store open (task 4.2) |
| Release gate | 1 for mechanics (`StoreReleaseGateTest`, `released` V20, UI button, smoke WARN) ; open human rollout check (4.2); not coupled to readiness | treat as 2 if the coupling to readiness is expected |
| Floorplan import (underlay) | 2 | PNG/JPEG + two-point calibration implemented (`LayoutUnderlayService`, `UnderlayPanel`, `editor-underlay.spec.ts`, V15); no PDF/SVG/CAD, no auto-trace; only unit test for 2 functions in `underlay.test.ts` |
| Placement planning | 5 to 3 | Python planner + shared rule + editor CSV import + overlay are implemented and tested (`test_planner.py`, `test_units.py`, `coverage.test.ts`, `editor-plan-import.spec.ts`); archived changes `add-beacon-placement-planner`, `add-editor-beacon-coverage-overlay`; radius model unvalidated against field data and outside the admin UI, so 3 (partial); the spec capability `beacon-placement-planning` exists |
| Reachability validation | 4 (spec) / 5 | spec `Routing uses walkable areas` ("explicit no-route state") is client-side; only `unreachableShelves` (Swift DEBUG log + unit tests `UnreachableShelfTests`) and an editor heuristic warning exist; no server/editor connectivity check, so for the onboarding pipeline it is effectively 6 (planned, not started) |

---

## 9. Test and build commands (as CI uses them)

Source: `.github/workflows/ci.yaml`, `backend/indooro_server/pom.xml`, `application.properties`.

Backend (`backend/indooro_server`, Quarkus 3, `maven.compiler.release` 17 compiled with JDK 21 in CI):

- Full verification: `cd backend/indooro_server && mvn -B verify` (CI sets `STORE_ISOLATION_OPENSEARCH_PORT=9200`; no `-DskipTests`). Wrapper `./mvnw` present. Surefire 3.2.5 with JaCoCo (`quarkus-jacoco`, report `target/site/jacoco`).
- Docker/Testcontainers/Dev Services: **not required for the default suite.** No Testcontainers or `@QuarkusTestResource`/DevServices references in `src/test`. `%test` profile (`application.properties` lines 125-136): OIDC disabled, `quarkus.flyway.migrate-at-start=false`, `quarkus.hibernate-orm.database.generation=none`, scheduler off, `startup-prepare` off; tests mock repositories/clients (no database). The datasource is declared (`db-kind=postgresql`) but no DB is started in tests UNVERIFIED for local runs without Postgres (CI shows it works with only an OpenSearch service).
- OpenSearch needed only for integration tests that use a real instance: `StoreIsolationOpenSearchIntegrationTest` (port from `STORE_ISOLATION_OPENSEARCH_PORT`, default 9201; **skipped locally if unreachable, fails when `CI=true`**), `ProductReindexIntegrationTest` (assumption-based skip). CI runs an `opensearchproject/opensearch:2.9.0` service container (single node, security disabled).
- Full onboarding IT (not in CI): `scripts/ops/full_run/run_full_local.sh [dataset-dir] [out-dir]` needs Docker (postgres:16 on 55432, opensearch 2.9 on 59200), JDK 21, Node 22+, openssl; runs `StoreOnboardingFullRunIT` with `-Dfullrun.payload=...` (class name ends with `IT`, so surefire defaults skip it).
- Ops scripts: `python3 -I -m unittest discover scripts/ops` (CI step "Test ops scripts"); pilot-data converter: `python3 -I -m unittest discover scripts/pilot-data` (not wired into `ci.yaml` per grep, UNVERIFIED whether another workflow runs it); planner: `python3 -I -m unittest discover scripts/beacon-planner` (task 4.1 of the archived change; not in `ci.yaml`).
- Contract job (separate, docker only for oasdiff): `npm ci`, `npm run contract:lint`, `contract:test`, `contract:types:check`, `contract:mobile:check`, `contract:parity`, `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

Admin UI (`admin-ui`, Node `^22.13 || ^24`, `.nvmrc`):

- `npm ci --no-audit --no-fund`; unit tests `npm test` (`node --import tsx --test src/api/*.test.ts src/*.test.ts src/editor/*.test.ts`); `npm run lint`; `npm run typecheck`; `npm run build` (typecheck + vite); `npm run package:candidate` (builds into `backend/.../resources/META-INF/resources/admin/next/`, CI backend job runs `npm test`, `package:candidate`, `check:bundle`).
- Browser: `npm run test:browser` (Playwright `functional` + `a11y` projects; `pretest:browser` builds and verifies the candidate; CI installs Chromium via `npx playwright install --with-deps chromium`), visual: `npm run test:visual -- --update-snapshots=none` (Linux baselines; `visual-baselines.sh` at repo root).
- Live tests (`test:live*`) need a running stack and credentials; not run in CI.
- Swift decode parity: `npm run test:swift-layout`, `test:swift-routing`, `test:swift-endpoint`.

---

## 10. Gaps and recommendations (for the program backlog, not implemented)

1. Add a **reachability service** (server-side, same blocking rule as Swift/Java/Python): BFS from the entrance over walkable cells, report unreachable shelves and disconnected components as BLOCKING readiness findings; reuse in the editor as a live overlay. Highest value, no schema change.
2. **Explicit scale/origin metadata** in the layout (`unit: "m"`, `cellSizeMeters`, optional `origin`), validated and copied from underlay calibration; resolves spec "Layout grid and scale are explicit".
3. **Single source for beacon identity**: either drop identity copies from layout elements and join via `beaconDbId`, or make activation compare identity and offer auto-sync; add beacon coordinates/height to the registry or a documented layout-only contract; add hardware attributes (model, TX power, interval, battery date) if the field protocol needs them.
4. **Release gate coupled to readiness** (warn or block unless GREEN/YELLOW with acknowledgement); stop serving the demo fallback layout for unreleased/no-layout stores or mark it explicitly.
5. **Catalog lifecycle**: replace-mode import (delete missing within the store, with dry run), stable external product key instead of auto ids, backend-side layoutCode existence check against the ACTIVE layout, PDF/Belegplan converter with price and an admin UI entry.
6. **Layout concurrency and history**: base-version precondition on save, layout diff, retention.
7. **Editor productivity**: multi-select/copy/paste, shelf modules/templates, 0.5 m snapping, PDF page to image in the browser (PDF.js), aisle/zone drawing, route preview from entrance to a selected shelf.
8. **Evidence**: run the pipeline on one real store (open human tasks 3.6/5.2/4.2), record durations per step to replace the doc estimates, and decide US-31 (radius, k, share) with field data.
9. Fix doc drift: `STORE_DATA_ENTRY.md` (BEACON_STANDARD exists), `add-store-scoped-catalog/tasks.md` 4.3 (iOS now sends `storeCode`), `kit/spar-markt/README.md` ("25 x einzeln zuweisen" vs multi-assign in UI), Java readiness vs Swift anchor handling.

## Key paths

- Backend: `backend/indooro_server/src/main/java/at/htl/{service/LayoutDocumentValidator.java, admin/service/StoreLayoutAdminService.java, admin/service/MobileStoreService.java, admin/service/BeaconAdminService.java, admin/readiness/StoreReadinessEvaluator.java, service/ProductBulkService.java, resource/admin/AdminProductResource.java, service/PdfImportService.java}`, `src/main/resources/{db/migration, readiness/coverage-rule.json, opensearch/products-index.json, default-layout.json}`.
- Admin UI: `admin-ui/src/editor/*`, `admin-ui/src/{storeSetup.ts, ReadinessPage.tsx, BeaconsPage.tsx, catalogSheet.ts, catalogImportRunner.ts, catalogCsvImport.ts, StoreDetailPage.tsx, SearchIndexPage.tsx}`.
- Scripts: `scripts/pilot-data/csv_to_ndjson.py`, `scripts/beacon-planner/*`, `scripts/ops/{full_run, load_store_catalog.py, migrate_products_to_store.py, pilot_smoke.py, smoke_check.sh}`.
- Docs: `docs/pilot-readiness/operations/{MARKT_EINRICHTEN.md, STORE_DATA_ENTRY.md, LAYOUT_CONVENTIONS.md, STORE_ONBOARDING_CHECKLIST.md}`, `docs/pilot-readiness/hardware/{PLANNER.md, BEACON_STANDARD.md}`, `docs/pilot-readiness/kit/spar-markt/README.md`.
- OpenSpec: `openspec/specs/{store-layout-management, beacon-placement-planning, product-catalog-search, pdf-catalog-import, admin-platform-management, domain-model, mobile-store-detection}/spec.md`; changes `add-store-setup-checklist`, `add-store-release-gate`, `add-store-scoped-catalog`, `prepare-pilot-store-operations`, `rebuild-admin-platform`; archived `2026-10-18-add-beacon-placement-planner`, `2026-10-17-add-editor-floorplan-underlay`, `2026-10-17-add-editor-beacon-coverage-overlay`, `2026-10-17-add-store-pilot-readiness-check`, `2026-11-04-add-beacon-consistency-readiness`, `2026-11-04-add-readiness-coverage-profiles`, `2026-11-04-scope-readiness-to-own-catalog`.
