# store-layout-management Specification

## Purpose
Defines store-specific layout versioning, admin layout editing, active/current layout publication, mobile layout access, product-to-layout mapping, routing constraints, and MVP layout assumptions.
## Requirements
### Requirement: Store layouts are versioned per store
The system SHALL manage store layouts as store-specific versions and SHALL identify which version is active/current for client use.

#### Scenario: New layout version is created
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** an authorized admin saves a new layout version for a store
- **THEN** the version belongs to that store and can be distinguished from prior versions

#### Scenario: Current layout is requested
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a client requests the current layout for a store
- **THEN** the system returns the active version for that store if one exists

### Requirement: Admin layout editor manages physical map objects
The Admin Platform SHALL support layout data that can represent physical map objects such as walls, shelves, aisles, cashiers, entrances, and points of interest.

#### Scenario: Store employee edits shelf layout
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** an authorized user edits shelf or aisle objects in the admin layout workflow
- **THEN** the saved layout data can represent those objects for later mobile display and routing

#### Scenario: Layout contains entrance and cashier
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a layout contains entrance or cashier objects
- **THEN** the layout data preserves them as meaningful map objects rather than anonymous decorative elements

### Requirement: Layout editor workflows are no-code oriented
The system SHALL treat layout editing as an admin/staff workflow that should be usable without code changes and can support draw, move, resize, rotate, snap, group, delete, and layer concepts as future editor capabilities.

#### Scenario: Future snapping behavior is added
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a future change adds snap-to-grid or object snapping
- **THEN** it must preserve the saved layout data contract and document the interaction in OpenSpec

#### Scenario: Future layer behavior is added
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a future change adds layout layers
- **THEN** the change must define how layer visibility and persistence work before implementation

### Requirement: Mobile current-layout route is public
The system SHALL expose the current layout needed by the mobile customer experience through a public mobile route unless a future OpenSpec change explicitly changes that route boundary. When no active store layout exists, the route SHALL return a distinguishable fallback/default layout response rather than presenting it as a persisted active layout.

#### Scenario: Anonymous mobile client opens map
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** an anonymous mobile client requests `/api/mobile/stores/{storeId}/layout/current`
- **THEN** the backend returns the active layout for that store without requiring admin login

#### Scenario: Store has no active layout
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a mobile client requests the current layout for a store without an active layout
- **THEN** the system returns an explicit fallback/default layout response with no persisted layout id so the client does not mistake it for an active saved layout

#### Scenario: Client displays fallback layout
- **GIVEN** a mobile layout response has no persisted layout id or is otherwise marked as fallback/default
- **WHEN** the mobile client renders the map
- **THEN** the client can show fallback/debug context while still keeping map display usable

### Requirement: Admin layout routes are protected
The system SHALL protect admin layout routes under `/api/stores/{storeId}/layout/*` and SHALL apply role/scope checks before reading or mutating layout versions.

#### Scenario: Admin edits any store layout
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** an authenticated `admin` edits a layout for any store
- **THEN** the system allows the operation if existing layout validation passes

#### Scenario: Store manager edits another store layout
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a `store-manager` tries to edit a layout outside the assigned store
- **THEN** the system rejects the operation

### Requirement: Product locations map to layout targets
The system SHALL enable products with valid layout codes to map to layout targets such as shelf areas or nearby walkable target points.

#### Scenario: Product has valid layout code
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a product with a valid layout code is selected
- **THEN** the mobile experience can identify the corresponding layout target when the layout contains matching location data

#### Scenario: Layout target is blocked
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a product location maps to a shelf or blocked object
- **THEN** routing should target a nearby walkable point rather than routing through the blocked object

### Requirement: Routing uses walkable areas
The mobile routing model SHALL route through walkable areas such as aisles and SHALL avoid walls, shelves, and other blocked layout objects.

#### Scenario: Route is calculated to product target
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a mobile client calculates a route to a product target
- **THEN** the route follows walkable layout space and avoids blocked objects

#### Scenario: No walkable path exists
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** no valid walkable path exists between start and target
- **THEN** the client or backend route workflow must show an explicit no-route state rather than drawing an invalid path

### Requirement: MVP layout assumptions are explicit
The system SHALL treat one-floor layouts, approximate grid/vector representation, and one-product route targets as MVP assumptions unless expanded by a future OpenSpec change.

#### Scenario: Multi-floor support is requested
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a future change requests multi-floor navigation
- **THEN** the proposal must define floor transitions, layout data shape, and route behavior

#### Scenario: Shopping-list optimization is requested
- **GIVEN** store layout data and route-capable map context are available
- **WHEN** a future change requests optimized routes across multiple products
- **THEN** the proposal must define ordering, route recalculation, and UI behavior before implementation

### Requirement: Layout grid and scale are explicit
The system SHALL treat the store map as a grid/vector layout with real-world scale metadata sufficient for positioning and route calculation. The scale is the convention defined by `spatial-store-model`: one layout unit is one metre, the origin is the top left corner, x grows to the right and y grows downwards; the layout JSON SHALL NOT carry a separate scale field, and implementations SHALL NOT assume any other unit.

#### Scenario: Layout is loaded by mobile app
- **GIVEN** a layout JSON contains `gridSize` and positioned elements
- **WHEN** the mobile app loads the layout
- **THEN** it can derive map bounds and route graph coordinates from that layout

#### Scenario: Physical scale is needed
- **GIVEN** route distance, beacon accuracy, or AR alignment depends on map units
- **WHEN** a future change changes grid scale
- **THEN** it must document the relationship between map units and real metres

#### Scenario: Distance in metres from layout units
- **GIVEN** two points (2.5, 1.5) and (5.5, 5.5) of one layout
- **WHEN** a client reports their distance
- **THEN** it reports 5.0 m without applying a scale factor

### Requirement: Layout objects include routable access semantics
The layout model SHALL allow blocked physical objects such as shelves and walls to remain separate from walkable aisles and access points used for navigation. Walkable cells, aisles and the access cell of a target shelf SHALL be derived from the layout by the rules of `spatial-store-model`; they SHALL NOT be stored in the layout JSON.

#### Scenario: Product maps to shelf slot
- **GIVEN** a product layout code resolves to a shelf, segment, compartment, or slot
- **WHEN** the route target is calculated
- **THEN** the route target is placed at a nearby walkable access point rather than inside the blocked shelf geometry

#### Scenario: Shelf has access angle metadata
- **GIVEN** a layout element includes `accessAngle` or equivalent access metadata
- **WHEN** navigation target placement uses that element
- **THEN** the app can choose the aisle-facing approach side more accurately

#### Scenario: Access cell is derived, not stored
- **GIVEN** a layout JSON with shelves and no stored graph or access data
- **WHEN** any client derives the access cell of a shelf with the `spatial-store-model` rules
- **THEN** all clients obtain the same cell as the conformance vectors state

### Requirement: Layout JSON preserves editor fields
The layout JSON contract SHALL preserve fields needed by the admin editor and mobile app, including `shopName`, `gridSize`, `elements`, element `type`, coordinates, dimensions, label/category/meter, rotation, access angle, lock state, and beacon identifiers where present.

#### Scenario: Editor saves layout
- **GIVEN** an authorized user saves a layout from the admin editor
- **WHEN** the layout JSON is persisted
- **THEN** editor/mobile fields needed for display, routing, and beacon placement are preserved

#### Scenario: Mobile app decodes layout
- **GIVEN** the mobile app receives layout JSON
- **WHEN** optional editor fields are absent
- **THEN** the app treats absent optional fields as unavailable rather than failing the whole layout unless required fields are missing

### Requirement: Map display supports zoom and rotation
The customer-facing map experience SHALL support zoomable map inspection and SHALL preserve layout rotation metadata so rotated shelves or elements display consistently.

#### Scenario: Customer inspects map
- **GIVEN** a store layout is visible
- **WHEN** the customer zooms or pans the map
- **THEN** the map remains usable for finding product and route context

#### Scenario: Shelf is rotated
- **GIVEN** a layout element contains `rotation`
- **WHEN** the admin editor saves and the customer/mobile map renders that layout
- **THEN** the rotated element is preserved instead of being flattened to an unrotated block

### Requirement: Admin editor can place beacons in store context
The admin layout editor SHALL support placing beacon elements from the beacons assigned to the selected store so mobile positioning can use the active layout as calibration input.

#### Scenario: Store editor context loads
- **GIVEN** a store has assigned active beacons
- **WHEN** an authorized user opens `/admin/editor/?storeId=<storeId>`
- **THEN** the editor can show those assigned beacons for placement in the layout

#### Scenario: No free beacon remains
- **GIVEN** all assigned beacons are already used or no eligible beacon is available
- **WHEN** the user tries to add another beacon element
- **THEN** the editor shows an explicit unavailable/empty state

### Requirement: Layout editor keeps legacy and store modes distinct
The layout editor SHALL keep legacy global layout mode and store-specific layout mode distinct until a future change removes the legacy compatibility layer.

#### Scenario: Editor opens without store id
- **GIVEN** the editor is opened without `storeId`
- **WHEN** it loads and saves layout data
- **THEN** it uses the legacy/global layout flow

#### Scenario: Editor opens with store id
- **GIVEN** the editor is opened with `storeId`
- **WHEN** it loads and saves layout data
- **THEN** it uses store-specific layout versions for that store

### Requirement: Test-room layout artifacts are supporting inputs
The PDF test-room layout artifact SHALL be treated as supporting calibration/test context and SHALL NOT replace the JSON layout contract.

#### Scenario: Test room PDF is reviewed
- **GIVEN** `docs/archive/sprints/Layoutplan-Testraum.pdf` contains a simple shelf/beacon sketch with approximate dimensions
- **WHEN** a future change uses it for tests
- **THEN** the change must translate needed geometry into explicit layout JSON or test data

### Requirement: Layout editor is a dedicated planning tool
The redesigned layout editor SHALL present a dedicated editor workspace with a tool toolbar, canvas, inspector panel, layer or element list, status bar, save/publish controls, validation panel, and store context where applicable.

#### Scenario: Staff opens store editor
- **WHEN** an authorized user opens `/admin/editor/?storeId=<storeId>`
- **THEN** the editor shows the selected store context, assigned beacons, current layout version information, editor tools, canvas, inspector, element list, and save/publish status

#### Scenario: Staff opens legacy editor
- **WHEN** an authorized user opens `/admin/editor/` without a `storeId`
- **THEN** the editor clearly indicates legacy/global mode and preserves the legacy layout API behavior until a future change removes that compatibility mode

### Requirement: Editor tools use explicit modes
The layout editor SHALL expose explicit interaction modes for selecting, moving, drawing or adding, editing, and deleting layout elements, and SHALL make the active mode visually and programmatically clear.

#### Scenario: User switches tool mode
- **WHEN** the user switches between select, move, draw/add, edit, and delete modes
- **THEN** the active mode, allowed canvas interactions, cursor behavior, and keyboard shortcuts update consistently

#### Scenario: User deletes an element
- **WHEN** the user deletes a selected layout element
- **THEN** the editor asks for confirmation when the deletion affects routable, beacon, product-position, entrance, cashier, or other critical map semantics

### Requirement: Editor canvas supports professional map manipulation
The layout editor SHALL support zoom, pan, grid visibility, grid size, snap-to-grid, element snapping where practical, keyboard movement, and stable map bounds without changing the persisted layout JSON contract.

#### Scenario: User adjusts view
- **WHEN** the user zooms, pans, or toggles the grid
- **THEN** the canvas remains correctly framed, elements remain selectable, and map coordinates continue to correspond to the saved grid/vector layout

#### Scenario: User moves an element
- **WHEN** the user moves an element with snapping enabled
- **THEN** the element position snaps to the configured grid or valid snap target and remains within the map bounds

### Requirement: Editor inspector edits selected element details
The layout editor SHALL provide an inspector for the selected element that exposes relevant fields such as type, label, category, layout code or product-position metadata, coordinates, dimensions, rotation, access angle, lock state, beacon identity, and validation status.

#### Scenario: Shelf is selected
- **WHEN** the user selects a shelf, aisle, wall, entrance, cashier, or point-of-interest element
- **THEN** the inspector shows editable fields appropriate to that element type and prevents invalid values from being saved silently

#### Scenario: Beacon is selected
- **WHEN** the user selects a beacon element in store-specific mode
- **THEN** the inspector lets the user choose from beacons assigned to the store and prevents duplicate placement of the same active beacon

### Requirement: Editor provides layout validation and readiness feedback
The layout editor SHALL validate layout readiness before save/publish, including required map metadata, out-of-bounds elements, overlapping blocked elements, missing entrances where required by current routing assumptions, unassigned beacons, duplicate beacons, invalid product-position metadata, and elements that cannot support routing.

#### Scenario: User validates layout
- **WHEN** the user opens validation or attempts to publish a layout
- **THEN** the editor lists blocking errors and non-blocking warnings with direct links or selection affordances for affected elements

#### Scenario: Layout has warnings only
- **WHEN** a layout has warnings but no blocking errors
- **THEN** the editor allows save and requires an explicit publish confirmation that explains the remaining warnings

### Requirement: Editor supports version save, publish, and preview
The layout editor SHALL preserve store-specific versioning while distinguishing draft save, publish/activate, import/export, and preview actions.

> **Status 2026-12-12 — PARTLY MET:** a draft save does not detect concurrent edits; two editors saving from the same base both succeed and the later save wins (`StoreLayoutAdminService` only serialises saves per store with `lockStore`). Only publish checks `expectedActiveLayoutId`. Tracked: add-staged-store-readiness.

#### Scenario: User saves a draft
- **WHEN** the user saves a layout draft for a store
- **THEN** a new store-specific layout version with the next version number is created (a draft is never updated in place) without replacing the active mobile layout unless the user publishes it

#### Scenario: User publishes a layout
- **WHEN** the user publishes or activates a store layout
- **THEN** the backend keeps one active layout version for the store and prior active versions remain inspectable according to the existing versioning model

#### Scenario: User previews mobile layout
- **WHEN** the user opens mobile preview from the editor
- **THEN** the preview renders the active or draft layout in a mobile-sized view and indicates unresolved beacons, product positions, and routing readiness

### Requirement: Editor preserves layout compatibility
The redesigned layout editor SHALL preserve the current layout JSON fields and public/mobile layout behavior unless a future OpenSpec change explicitly modifies the layout contract.

#### Scenario: Redesigned editor saves layout
- **WHEN** the redesigned editor persists layout JSON
- **THEN** fields such as `shopName`, `gridSize`, `elements`, element `type`, coordinates, dimensions, label/category/meter, rotation, access angle, lock state, and beacon identifiers remain available for existing admin and mobile consumers

#### Scenario: Mobile app loads current layout
- **WHEN** the mobile app requests the current layout after an admin redesign implementation
- **THEN** the mobile layout response remains compatible with the existing iOS/customer rendering and routing assumptions

### Requirement: Store readiness report covers layout, products and beacons
The backend SHALL provide `GET /api/stores/{storeId}/readiness` for authenticated users with role `admin`, or `region-manager`, `store-manager`, `store-editor` or `store-viewer` within their scope, and SHALL return HTTP 403 outside the scope and HTTP 401 without login. The report SHALL evaluate the store's active layout version and the store's products and SHALL list blocking errors (no active layout, not exactly one entrance, product whose `layoutCode` matches no shelf by exact category and meter, target shelf without label) and warnings (shelf without products, beacon assigned but not placed, more than 5 % of walkable cells with fewer than three placed beacons within the radius, grid size outside 5–200 units), each with the affected element or product id. The report is advisory: no save, activation or release endpoint evaluates its verdict, so a red report blocks nothing. The admin platform SHALL show the report on a page „Pilot-Bereitschaft“ per store with links to the affected editor element or product and an export as Markdown.

#### Scenario: Product points to a missing shelf
- **GIVEN** the active layout of store A has shelves `310/1` and `310/2` and product 42 has layoutCode `31/1/1/1`
- **WHEN** an admin opens „Pilot-Bereitschaft“ for store A
- **THEN** a blocking error names product 42 and its layoutCode, and the summary is red

#### Scenario: Ready store
- **GIVEN** store A has one entrance, labeled target shelves, all products matched and sufficient beacon coverage
- **WHEN** a store manager of store A opens the page
- **THEN** the summary is green and the Markdown export lists zero blocking errors

#### Scenario: Out-of-scope access
- **GIVEN** a store manager of store B
- **WHEN** they call `GET /api/stores/{A}/readiness`
- **THEN** the response is HTTP 403

### Requirement: Readiness report checks beacon registry consistency
The store readiness report SHALL compare the beacons registered for the store (table `beacons`, the source of `GET /api/mobile/stores/beacon-identities`) with the beacon elements of the active layout by uuid, major and minor, ignoring case and dashes. It SHALL report as blocking findings: a registered or layout beacon with an all-zero UUID (`BEACON_UUID_ALL_ZERO`), a registered beacon without major or minor (`BEACON_MAJOR_MINOR_MISSING`), two beacons of the store with the same uuid, major and minor (`BEACON_IDENTITY_DUPLICATE`), a layout beacon linked to a registered beacon whose identity differs (`BEACON_IDENTITY_MISMATCH`) and a layout beacon without a registered beacon of the same identity (`LAYOUT_BEACON_NOT_REGISTERED`). A registered beacon that is not placed in the layout SHALL stay a warning. The admin readiness page SHALL show the number of deviations, or state that there are no beacons to compare instead of calling the store consistent.

#### Scenario: Zero UUID in the registry
- **GIVEN** a registered beacon `Indooro5` with UUID `00000000000000000000000000000000`
- **WHEN** the readiness report is evaluated
- **THEN** it contains a blocking finding `BEACON_UUID_ALL_ZERO` with beacon code `Indooro5` and the status is RED

#### Scenario: Layout and registry disagree
- **GIVEN** a layout beacon with identity `…:1:17` linked by code to a registered beacon with identity `…:1:15`
- **WHEN** the readiness report is evaluated
- **THEN** it contains a blocking finding `BEACON_IDENTITY_MISMATCH` for that layout element

#### Scenario: Store without beacons
- **GIVEN** no registered and no placed beacons
- **WHEN** the admin readiness page renders the report
- **THEN** it shows "Keine Beacons zum Vergleichen" and not "stimmen überein"

### Requirement: Readiness coverage uses a per-store profile and never reports uncomputed coverage
Each store SHALL have a coverage profile (`stores.readiness_profile`, default `market`). The profile `market` SHALL be the top-level values of `readiness/coverage-rule.json` (unchanged); other profiles SHALL be defined under `profiles` in the same file, override only the fields they name and inherit the rest. The store readiness report SHALL evaluate the coverage with the store's profile, SHALL use the profile's radius when no `radius` parameter is given, and SHALL return `profile`, `minBeaconsPerCell` and `maxLowCoverageShare` next to the radius. Only role `admin` SHALL change a store's profile; an unknown profile id SHALL be rejected with HTTP 400. The report SHALL set `coverageComputed` to false when no coverage was calculated (no active layout, or a grid that is missing, smaller than 1 m or larger than 1 000 000 cells) and, for an active layout, SHALL add the warning `COVERAGE_NOT_COMPUTED`; the admin readiness page SHALL then show "Abdeckung nicht berechnet" and SHALL NOT show a coverage share. A profile SHALL NOT skip the calculation, and the page SHALL show the profile, the rule and the computed share together.

#### Scenario: Empty test room with the testroom profile
- **GIVEN** an empty 20×20 m layout with nine beacons in a 3×3 raster, registered, and a store with profile `testroom`
- **WHEN** the readiness report is evaluated without a radius
- **THEN** the radius is 10 m, 8 of 400 cells are under-covered, the status is GREEN and the report names the profile `testroom`

#### Scenario: Same room with the default profile
- **WHEN** the same layout is evaluated for a store with profile `market`
- **THEN** the radius is 8 m, 136 of 400 cells are under-covered and the status is YELLOW with `LOW_BEACON_COVERAGE`

#### Scenario: Profile change by a non-admin
- **WHEN** a store manager sends a store update with `readinessProfile: "testroom"`
- **THEN** the request is answered with HTTP 403 and the profile stays unchanged

#### Scenario: Grid missing
- **GIVEN** an active layout without a grid size
- **WHEN** the report is evaluated
- **THEN** `coverageComputed` is false, the report contains `COVERAGE_NOT_COMPUTED` and the page shows "Abdeckung nicht berechnet"

### Requirement: Readiness checks a store's own catalog and ignores the global catalog when one exists
The store readiness report SHALL treat a product as the store's own when its `storeId` equals the store UUID or its `storeCode` equals the store code. A product with neither field SHALL be a global catalog product. When the store has at least one own product, the report SHALL evaluate only the own products (shelf matching and duplicate product ids), SHALL NOT create `PRODUCT_NO_SHELF` or `DUPLICATE_PRODUCT_ID` findings from global products, and SHALL return the number of ignored global products as `counts.skippedGlobalProducts`. When the store has no own product, the report SHALL evaluate the global catalog as before and SHALL return `counts.skippedGlobalProducts` 0. `counts.products` SHALL be the number of products that were evaluated.

#### Scenario: Store with own products and a global catalog
- **GIVEN** a store with 2 own products that match a shelf and 5 global products that match no shelf, with ids that also occur among the own products
- **WHEN** the readiness report is evaluated
- **THEN** the report contains no `PRODUCT_NO_SHELF` and no `DUPLICATE_PRODUCT_ID` finding, `counts.products` is 2 and `counts.skippedGlobalProducts` is 5

#### Scenario: Store without own products
- **GIVEN** a store without own products and a global catalog with one product that matches no shelf and one id that occurs twice
- **WHEN** the readiness report is evaluated
- **THEN** the report contains `PRODUCT_NO_SHELF` and `DUPLICATE_PRODUCT_ID` for those products and `counts.skippedGlobalProducts` is 0

### Requirement: Readiness page radius starts at the store profile's radius
The admin readiness page SHALL request the report without a `radius` parameter on first load, so the server uses the default radius of the store's coverage profile, and SHALL show the radius of the report in the radius input. A radius the user typed or applied SHALL stay in the input and be sent with later requests until a report names a different coverage profile; the input SHALL then show the default radius of the new profile.

#### Scenario: Testroom store opens the page
- **GIVEN** a store with profile `testroom`
- **WHEN** the readiness page opens
- **THEN** the first request has no `radius` parameter and the input shows 10,0

#### Scenario: Manual radius and profile change
- **GIVEN** the page shows the profile `testroom` and the user applied 12,5
- **WHEN** a later report names the profile `market`
- **THEN** the next request has no `radius` parameter and the input shows 8,0

### Requirement: Backend layout rejection rules are covered by the parity inventory
Every rejection message of `LayoutDocumentValidator` SHALL be listed (exact final literal) in `javaMessages` of `tools/sim-lab/storegen/parity/layout-document-parity.json` and have at least one case that the validator rejects with a message ending in that literal. The backend test `LayoutDocumentParityTest` SHALL fail if a case's verdict or rejecting message differs from the file.

#### Scenario: Rejected case carries its rule
- **GIVEN** the case `id-duplicate` citing message `id-duplicate`
- **WHEN** `LayoutDocumentParityTest` runs it through the publish sequence
- **THEN** the validator throws a 400 whose message ends with the listed literal of `id-duplicate`

#### Scenario: Reworded message
- **GIVEN** the message of rule `id-duplicate` is reworded in `LayoutDocumentValidator.java`
- **WHEN** `LayoutDocumentParityTest` runs
- **THEN** it fails naming the case id and the expected literal

#### Scenario: Element count limit
- **GIVEN** the expanded case with 5001 elements and the case with 5000 elements
- **WHEN** both run through `validate`
- **THEN** the first is rejected with the literal of message `element-count` and the second is accepted

### Requirement: Layout validation rejects one beacon placed twice under alias identifiers
`LayoutDocumentValidator.validate` SHALL derive for every beacon element the effective beacon key that the publish-time assignment check uses (trimmed `beaconId`, else trimmed `beaconCode`, else trimmed `identityKey`, compared case-sensitively; an empty key is no key) and SHALL reject a layout in which a second beacon element has the same effective key as an earlier one with HTTP 400 and the message `elements[<index>].beaconId ist doppelt vorhanden.`. Every document that was rejected before SHALL keep its rejection message, and the shared parity fixture SHALL contain these cases with the same expectation on the backend side, registered under the existing divergence of the beacon rules while the generator copy does not mirror beacons.

#### Scenario: Trailing space does not make a second beacon
- **GIVEN** a layout with the beacons `{beaconId:"B1"}` and `{beaconId:"B1 "}`
- **WHEN** `validate` runs
- **THEN** it throws a 400 whose message ends with `.beaconId ist doppelt vorhanden.` and names `elements[1]`

#### Scenario: beaconCode is the same beacon as beaconId
- **GIVEN** a layout with the beacons `{beaconId:"B1"}` and `{beaconCode:"B1"}`
- **WHEN** `validate` runs
- **THEN** it throws a 400 whose message ends with `.beaconId ist doppelt vorhanden.`

#### Scenario: Blank beaconId falls back to beaconCode
- **GIVEN** a layout with the beacons `{beaconId:"  ", beaconCode:"B1"}` and `{beaconCode:"B1"}`
- **WHEN** `validate` runs
- **THEN** it is rejected with `.beaconId ist doppelt vorhanden.`

#### Scenario: identityKey fallback
- **GIVEN** a layout with `{beaconId:"<uuid32>:1:1"}` and `{identityKey:"<uuid32>:1:1"}`
- **WHEN** `validate` runs
- **THEN** it is rejected with `.beaconId ist doppelt vorhanden.`

#### Scenario: Case differs
- **GIVEN** a layout with `{beaconId:"B1"}` and `{beaconId:"b1"}`
- **WHEN** `validate` runs
- **THEN** it is accepted, as the registry compares case-sensitively

#### Scenario: Only the first resolved key counts
- **GIVEN** a layout with `{beaconId:"B1", beaconCode:"X"}` and `{beaconCode:"X"}`
- **WHEN** `validate` runs
- **THEN** it is accepted

#### Scenario: Format error wins over alias duplicate
- **GIVEN** a layout with `{beaconId:"B1"}` and `{beaconId:"B1 ", major:1}` (major without minor)
- **WHEN** `validate` runs
- **THEN** the message is `elements[1] benoetigt Major und Minor gemeinsam.`, not the alias message, because the alias check runs after every other check of the element

#### Scenario: Existing rejections keep their message
- **GIVEN** two beacons with the same `identityKey`, or the same `beaconId` string, or the same uuid, major and minor under different ids
- **WHEN** `validate` runs
- **THEN** the message is the one it was before (`.identityKey ist doppelt vorhanden.` or `.beaconId ist doppelt vorhanden.`)

#### Scenario: Parity fixture carries the rule
- **GIVEN** the five new cases in `layout-document-parity.json`
- **WHEN** `LayoutDocumentParityTest` and `test_layout_parity.py` run
- **THEN** the backend rejects the alias cases with the literal of message `beacon-id-duplicate`, the Python copy accepts them under divergence `D-01` (not stale), and both sides accept the two control cases

#### Scenario: Generator layouts contain no beacon
- **GIVEN** the five committed `tools/sim-lab/storegen/fixtures/*.layout.json`
- **WHEN** the parity pytest inspects their elements
- **THEN** none has type `beacon` or a `beaconId`, `beaconCode` or `identityKey` key, and the backend still accepts all five

### Requirement: Legacy global layout writes require the admin role
The backend SHALL accept `POST /api/layout/current` only from authenticated users with the `admin` role, SHALL keep `GET /api/layout/current`, `GET /api/layout/history`, and `GET /api/layout/versions/{layoutId}` anonymous, and SHALL record the saving admin in the audit log.

#### Scenario: Admin saves the legacy layout
- **GIVEN** an admin uses the editor in legacy mode
- **WHEN** they save the layout
- **THEN** the backend stores a new history entry and returns its `layoutId` and `savedAt`

#### Scenario: Store manager saves the legacy layout
- **GIVEN** a store manager uses the editor in legacy mode
- **WHEN** they save the layout
- **THEN** the backend responds with HTTP 403 and the editor shows the permission error

#### Scenario: iOS loads the default layout
- **GIVEN** no session
- **WHEN** the iOS app requests `GET /api/layout/current`
- **THEN** the layout is returned

### Requirement: Editor commands preserve recoverable layout state
The layout editor SHALL record create, move, resize, rotate, delete, beacon selection, and inspector edits as reversible commands within an editing session. Saving, publishing, or reloading SHALL expose whether unsaved changes remain.

#### Scenario: User reverses a move
- **WHEN** a user moves a shelf and invokes undo followed by redo
- **THEN** its coordinates return to the prior values and then to the moved values without changing unrelated elements or the persisted active layout

#### Scenario: User leaves with unsaved changes
- **WHEN** a user navigates away from a modified draft
- **THEN** the editor warns that the current session contains unsaved changes and allows the user to stay

### Requirement: Layout publication is separate from draft work
The editor and backend SHALL distinguish saved draft versions from the active mobile version. Publishing SHALL require a validation result and confirmation. Mobile current-layout reads SHALL return only the active version or the documented fallback.

#### Scenario: Draft is saved when an active layout exists
- **GIVEN** a store has an active layout version
- **WHEN** staff saves a draft for that store
- **THEN** the draft is retrievable in the admin version list and the mobile current-layout response remains the previous active version

#### Scenario: First layout is saved as draft
- **GIVEN** a store has no active layout version
- **WHEN** staff saves its first layout as draft
- **THEN** the draft is retrievable by authorized staff and anonymous mobile current-layout reads continue to use the documented no-active-layout behavior

#### Scenario: Draft is published
- **WHEN** authorized staff publish a draft with no blocking validation errors and confirm the action
- **THEN** exactly that version becomes active, the former active version is retained in history, and mobile current-layout reads return the published content

#### Scenario: Historical store version is restored without altering its content
- **GIVEN** a store has an archived layout version and a different active version
- **WHEN** authorized staff open the archived version and confirm its reactivation without making an edit
- **THEN** exactly that archived version becomes active, the former active version remains in history, and mobile current-layout reads return the restored content

#### Scenario: Historical global layout is republished unchanged
- **GIVEN** an admin opens a prior global layout version
- **WHEN** the admin confirms publication without making an edit
- **THEN** a new global version containing that layout becomes current and is visible to mobile readers

#### Scenario: Global layout history exceeds a single search page
- **GIVEN** more global layout versions exist than one OpenSearch result page
- **WHEN** an admin publishes another global layout and opens recent history
- **THEN** the newly published version appears in newest-first order within the requested limit

#### Scenario: Admin loads older global layout versions
- **GIVEN** global layout history contains more than twelve versions
- **WHEN** an admin requests additional versions from the history panel
- **THEN** older versions become selectable while the newest versions remain visible

#### Scenario: History loading is retried during an edit
- **GIVEN** the store or global editor has unsaved changes and its version-history request fails
- **WHEN** the user retries the history request
- **THEN** the version list loads without replacing or saving the unsaved layout

### Requirement: Layout validation identifies actionable map problems
Validation SHALL distinguish blocking errors from warnings and SHALL identify the affected element or map context for out-of-bounds geometry, missing entrance, duplicate or unassigned beacons, invalid shelf metadata, and unreachable product targets where routing data is available.

#### Scenario: Invalid beacon placement is found
- **WHEN** a store layout contains an unassigned or duplicate beacon
- **THEN** validation identifies each affected element, prevents publish while the blocking problem remains, and allows the user to select it in the editor

#### Scenario: Direct store publication with an unassigned beacon is rejected
- **GIVEN** a store has no active assignment for a beacon placed in a saved layout
- **WHEN** an API client attempts immediate publication or activation of that layout
- **THEN** the backend rejects the publication and leaves the prior active layout unchanged

#### Scenario: Historical element IDs are repaired before publication
- **GIVEN** a saved draft contains string or missing element IDs
- **WHEN** staff opens it in the editor and repairs its IDs
- **THEN** every element receives a unique positive JSON integer that the iOS client can decode, the change is undoable, and the draft can be saved

#### Scenario: Published layouts require mobile-compatible IDs
- **WHEN** an API client publishes a global layout or activates a store layout containing a string, missing, or unsafe element ID
- **THEN** publication is rejected before replacing the active layout, while the same historical content remains saveable as a draft

#### Scenario: Shelf addresses stay unique for product routing
- **GIVEN** two shelves share a category and section or a shelf has only a bare category code
- **WHEN** staff assigns shelf sections
- **THEN** the editor preserves valid unique sections, assigns the remaining sections by map position, and records one undoable change

#### Scenario: Shelf category is chosen from the catalog
- **WHEN** staff selects an existing catalog category for a shelf
- **THEN** the editor assigns the first free section for that category, allows undo, and keeps manual code entry available if the catalog request fails

#### Scenario: Product positions lack a navigable shelf address
- **WHEN** a shelf has product positions or a layout code without a valid category and section
- **THEN** validation blocks publication and explains that customer and mobile routes require the shelf address

#### Scenario: Shelf layout code points to another shelf address
- **GIVEN** a shelf has category and section `310/1`
- **WHEN** its explicit layout code begins with another category or section, such as `525/2/1/1`
- **THEN** the editor blocks publication and both store activation and global publication reject the document while an existing draft remains editable

#### Scenario: Direct publication cannot bypass the shelf address check
- **GIVEN** a shelf has category and section `310/1` but its meter is `2`, another shelf uses `310/1`, or its address has a leading zero
- **WHEN** an API client publishes or activates the layout without an explicit shelf layout code
- **THEN** the backend rejects publication before replacing the public version, while a saved draft remains editable

### Requirement: Editor supports multi-selection
The layout editor SHALL let the user select several elements at once: Shift, Ctrl or Cmd + click toggles an element on the canvas and in the element list, a drag on empty canvas with the select tool selects every element whose bounds intersect the dragged rectangle (extending the selection when a modifier key is held), Ctrl/Cmd+A selects all elements and Escape clears the selection. Locked elements SHALL be selectable. With exactly one selected element the editor SHALL show the existing inspector and resize and rotate handles; with two or more it SHALL show the number of selected elements and the group actions instead. Selection changes SHALL NOT create undo steps.

#### Scenario: Toggle with modifier key
- **GIVEN** a layout with three shelves and shelf A selected
- **WHEN** the user Shift-clicks shelf B and then Shift-clicks shelf A
- **THEN** after the first click A and B are selected and the panel shows "2 Elemente ausgewählt"; after the second click only B is selected and the single-element inspector is shown

#### Scenario: Rubber-band selection
- **GIVEN** a layout with shelves inside and outside a rectangle on the canvas
- **WHEN** the user drags the rectangle with the select tool on empty canvas
- **THEN** exactly the elements whose bounds intersect the rectangle are selected and the history is unchanged

#### Scenario: Plain click on background
- **GIVEN** two selected elements
- **WHEN** the user clicks empty canvas without dragging and without a modifier key
- **THEN** the selection is empty

#### Scenario: Locked element in selection
- **GIVEN** a locked and an unlocked shelf
- **WHEN** the user selects both
- **THEN** both appear selected and no resize or rotate handle is shown

### Requirement: Editor applies group operations as single undo steps
With a selection of one or more elements the layout editor SHALL support moving the selection by pointer drag and by arrow keys (1 m, 10 m with Shift), aligning two or more elements to the left, horizontal centre, right, top, vertical centre or bottom edge of the union of their bounds, and deleting the selection after one confirmation. Moving SHALL keep the relative positions of the elements, SHALL snap the movement delta when snapping is on and SHALL stop at the grid boundary for the whole group. Locked elements SHALL NOT be moved, aligned or deleted but SHALL count as reference for alignment. Each operation SHALL be one undo step, and an operation that changes nothing SHALL NOT create an undo step.

#### Scenario: Group move keeps shape
- **GIVEN** shelves A at (2, 2) and B at (6, 2), both 3 × 1 m, selected, snapping on
- **WHEN** the user presses the right arrow once
- **THEN** A is at (3, 2) and B at (7, 2) and one undo restores both

#### Scenario: Group stops at the boundary
- **GIVEN** a 20 × 20 m grid, shelf A at (0, 5) and shelf B at (16, 5), both 4 × 1 m, selected
- **WHEN** the user moves the selection 3 m to the right
- **THEN** B is at x = 16 (its right edge is at 20), A stays at x = 0 and the distance between them is unchanged

#### Scenario: Align left
- **GIVEN** shelves at x = 2, 5 and 9 selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** all three have the left edge of the leftmost shelf (x = 2), their y positions and sizes are unchanged, and one undo restores the previous x values

#### Scenario: Locked element is a reference only
- **GIVEN** a locked shelf at x = 4 and an unlocked shelf at x = 9 selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** the unlocked shelf moves to x = 4 and the locked shelf is unchanged

#### Scenario: Nothing to change
- **GIVEN** two shelves with equal x selected
- **WHEN** the user chooses "Links ausrichten"
- **THEN** the history length is unchanged

#### Scenario: Group delete
- **GIVEN** three selected shelves, one of them locked
- **WHEN** the user presses Delete and confirms once
- **THEN** the two unlocked shelves are removed in one undo step and the locked shelf and its selection remain

### Requirement: Editor copies and pastes elements without creating invalid duplicates
The layout editor SHALL provide copy, paste and duplicate for the selection (keyboard shortcuts Ctrl/Cmd+C, Ctrl/Cmd+V, Ctrl/Cmd+D for two or more selected elements, and buttons). Copies SHALL get new unique numeric element ids, be unlocked and be offset by 1 m per paste of the same clipboard, kept inside the grid as a group. Copies of QR anchors SHALL get the next free `A<n>` anchor id. Copies of shelves SHALL NOT keep `layoutCode` or `productPositions`, and a copied shelf with a category code SHALL get the lowest unused section of that code in `category` (`CODE/SECTION`) and `meter`. Beacons SHALL NOT be copied and the editor SHALL tell the user how many were skipped. A paste SHALL be one undo step and SHALL select the pasted elements. The clipboard SHALL exist only inside the editor session and SHALL NOT use the system clipboard.

#### Scenario: Paste a shelf row
- **GIVEN** shelves `510/1`, `510/2` and `510/3` selected and copied, and no other shelf with code 510
- **WHEN** the user pastes once
- **THEN** three new shelves exist with categories `510/4`, `510/5` and `510/6` and the same `meter` numbers, positions offset by (1, 1), the pasted shelves are selected, the validation shows no `shelf-address-duplicate`, and one undo removes all three

#### Scenario: Product bindings are not copied
- **GIVEN** a selected shelf with `layoutCode` `510/1/2/1` and `productPositions` `["510/1/2/1"]`
- **WHEN** the user copies and pastes it
- **THEN** the copy has neither `layoutCode` nor `productPositions` and the original keeps both

#### Scenario: Anchors keep unique ids
- **GIVEN** a selected QR anchor with `anchorId` `A1` and an existing `A2`
- **WHEN** the user duplicates the selection together with a shelf
- **THEN** the copied anchor has `anchorId` `A3` and the validation shows no `anchor-duplicate`

#### Scenario: Beacons are skipped
- **GIVEN** a selection of two shelves and one beacon
- **WHEN** the user copies and pastes
- **THEN** two shelves are added, no beacon is added and the message states that 1 beacon was not copied

#### Scenario: Element limit
- **GIVEN** a layout with 4 999 elements and a selection of two shelves
- **WHEN** the user pastes
- **THEN** the document is unchanged and the message states the limit of 5000 elements

#### Scenario: Group at the border
- **GIVEN** a selection whose bounds touch the right and bottom grid edge
- **WHEN** the user pastes
- **THEN** the copied group lies completely inside the grid with its original relative positions

### Requirement: Editor inserts numbered shelf rows from templates
The layout editor SHALL offer the templates "Gondel (zweiseitig)" (two back-to-back rows of `shelf`), "Wandregal" (one row of `shelf`) and "Kühlregal" (one row of `cooler`) with the parameters module count, module length (0.5 to 10 m), depth (0.5 to 3 m), orientation (horizontal or vertical), optional category code (1 to 4 digits, first digit not 0) and optional first section. Inserting SHALL create all modules as adjacent axis-aligned elements in one undo step, centred on the visible canvas and kept inside the grid, and SHALL select them. At most 60 elements SHALL be created per insertion. For `shelf` templates with a category code every module SHALL get `category` `CODE/SECTION` and `meter` with consecutive unused sections, starting at the first section or at the lowest unused section of that code, and skipping sections already used by shelves of the same code. Without a category code no `category` or `meter` SHALL be written. The cooler template SHALL NOT write `category` or `meter`. Invalid parameters or a footprint larger than the grid SHALL leave the document unchanged and show a German message. The template defaults SHALL be documented as editor defaults and not as store measurements.

#### Scenario: Wall shelf with numbering
- **GIVEN** an empty 40 × 60 m layout and the Wandregal template with count 4, length 3, depth 1, horizontal, code 510, first section empty
- **WHEN** the user inserts it
- **THEN** four `shelf` elements 3 × 1 m are adjacent along x (x increasing by 3, same y), their categories are `510/1` to `510/4` with `meter` 1 to 4, rotation is 0, and one undo removes all four

#### Scenario: Gondola numbering across both sides
- **GIVEN** the Gondel template with count 3, length 3, depth 1, horizontal, code 520, first section 5
- **WHEN** the user inserts it
- **THEN** six shelves exist: row 0 has sections `520/5`, `520/6`, `520/7` and row 1, directly below (y increased by 1), has `520/8`, `520/9`, `520/10`

#### Scenario: Used sections are skipped
- **GIVEN** a layout with shelves `510/2` and `510/3` and the Wandregal template with count 3, code 510, first section empty
- **WHEN** the user inserts it
- **THEN** the new shelves have `510/1`, `510/4` and `510/5`

#### Scenario: Vertical orientation
- **WHEN** a vertical Wandregal with count 2, length 3, depth 1 is inserted
- **THEN** the modules are 1 m wide and 3 m high, stacked along y, rotation 0

#### Scenario: Cooler has no address
- **WHEN** the Kühlregal template with code 510 is inserted
- **THEN** the elements have type `cooler` and no `category` or `meter`

#### Scenario: Footprint does not fit
- **GIVEN** a 15 × 20 m grid and count 8, length 3 (24 m)
- **WHEN** the user inserts the horizontal template
- **THEN** the document is unchanged and the message says that the row does not fit in the layout

#### Scenario: Invalid category code
- **WHEN** the code is `0510` or `12345` or `abc`
- **THEN** the insert is rejected with a message and the document is unchanged

### Requirement: Group editing keeps the persisted layout contract
Selection state, clipboard contents and template parameters SHALL NOT be written to the layout JSON. Documents produced by group operations and templates SHALL contain only the element fields that the editor writes today, in store mode and in legacy/global mode, and SHALL remain compatible with the existing backend validation and the iOS layout decoder.

#### Scenario: Saved document
- **GIVEN** a layout edited with group move, paste and a template insertion
- **WHEN** the user saves a draft
- **THEN** the request body contains `shopName`, `gridSize` and `elements` with the usual element keys, no key named `selectedIds`, `clipboard` or `template`, and every `id` is a positive safe integer

#### Scenario: Legacy mode
- **GIVEN** the editor in legacy/global mode
- **WHEN** the user pastes a selection that contains no beacons
- **THEN** the behaviour and the saved format are the same as in store mode, and legacy beacon numbering `Indooro<n>` is unchanged

### Requirement: Editor previews the route between two points of the draft
The layout editor in store mode SHALL offer a read-only route preview, off by default, that draws the route between a chosen start and a chosen end on the open draft. The route SHALL be computed on the walkable grid of the spatial model (`spatial-store-model`) with the search rule of the mobile app: 4-neighbour moves of cost 1.0 per cell, a turn penalty of 1.5 for every change of direction, the heuristic of straight-line distance, and ties decided by total estimate, then cost so far, then node id, then direction. The preview SHALL show the route as a path through cell centres with the markers "A" (start) and "B" (end), its length in metres (number of steps) and its number of turns. The preview SHALL NOT change the layout document, the undo history or the dirty state, and SHALL NOT be shown in legacy (global) mode.

#### Scenario: Route around a shelf block
- **GIVEN** a draft with a shelf block between the entrance and a target shelf, and a free aisle around the block
- **WHEN** the operator enables the preview and chooses the entrance as start and the target shelf as end
- **THEN** the editor draws a path that avoids every blocked cell and shows its length and number of turns

#### Scenario: Preview does not touch the draft
- **GIVEN** an unmodified draft
- **WHEN** the operator enables the preview and picks start and end
- **THEN** the draft stays unmodified, undo is not available and saving is not offered as changed

#### Scenario: Same rule as the app on a tie
- **GIVEN** an open room where several shortest paths with the same turn count exist
- **WHEN** the route is computed twice on the same input, once with the elements in reverse order
- **THEN** both runs return the same path

### Requirement: Route endpoints are entrances, targets or clicked points
A start or end SHALL be one of: an entrance element (its entrance cell), a target element (its access cell as defined by the spatial model), or a point picked on the canvas (snapped to the nearest walkable cell centre, ties to the smaller node id, accepted only within 2.0 m). The operator SHALL be able to choose entrance and target endpoints from a list without a pointer. When the cell of an endpoint does not exist, the preview SHALL name the reason in German instead of drawing a route: the entrance is not on walkable ground, the element has no walkable access, or no walkable area is near the picked point. When an endpoint element is deleted from the draft, the endpoint SHALL be cleared and the panel SHALL say so. With several entrances the operator SHALL choose; with exactly one entrance it SHALL be the default start.

#### Scenario: Keyboard-only selection
- **GIVEN** the preview is enabled and the pointer is not used
- **WHEN** the operator chooses a start and an end from the lists in the panel
- **THEN** the route is computed and the result line is announced

#### Scenario: Picked point far from walkable cells
- **GIVEN** a draft with a large wall area
- **WHEN** the operator picks a point more than 2.0 m from any walkable cell centre
- **THEN** no route is drawn and the panel says that no walkable area is near

#### Scenario: Endpoint element deleted
- **GIVEN** the end is a shelf
- **WHEN** the operator deletes that shelf
- **THEN** the end is cleared, the route disappears and the panel says that the end element no longer exists

### Requirement: Missing routes are stated explicitly
When no walkable path exists between the two cells, the preview SHALL show "Kein Weg zwischen A und B" with a hint on blocked aisles and SHALL NOT draw any path. When start and end are in the same cell the preview SHALL state that and draw no path. When the analysis does not run (layout above the cell limit of the reachability analysis, worker failure) the preview SHALL say "Route nicht berechnet" or "Routenvorschau nicht verfügbar" and SHALL NOT claim that no route exists.

#### Scenario: Target walled in
- **GIVEN** a target shelf enclosed by walls and other shelves
- **WHEN** it is chosen as the end
- **THEN** the panel shows "Kein Weg zwischen A und B" and no path is drawn

#### Scenario: Layout above the limit
- **GIVEN** a layout whose grid exceeds the limit of the reachability analysis
- **WHEN** the preview is enabled
- **THEN** the panel shows "Route nicht berechnet" and does not show "Kein Weg"

### Requirement: Targets that cannot be reached from the start are listed
The preview SHALL list the target elements whose access cell is missing or lies in a different connected region than the start cell, with label and layout code, and SHALL mark them on the canvas with a dashed outline. The list SHALL be distinguishable without colour. The list SHALL be empty with the text "Alle Ziele erreichbar" when every target is reachable from the start. This list SHALL NOT change readiness findings.

#### Scenario: Region cut off by a wall
- **GIVEN** a wall that splits the floor and two target shelves behind it
- **WHEN** the start is the entrance on the other side
- **THEN** both shelves are listed as "nicht erreichbar" and outlined dashed

#### Scenario: Everything reachable
- **GIVEN** the demo layout with an open aisle system
- **WHEN** the start is its entrance
- **THEN** the panel shows "Alle Ziele erreichbar"

### Requirement: The preview follows the draft and is never stale
The shown route and list SHALL always belong to the current elements (including a drag in progress) and the current endpoints. While a new result is computed, the old path SHALL NOT be displayed as current; the panel SHALL show "wird berechnet". Large layouts SHALL be computed off the main thread with at most one request in flight, and replies for superseded inputs SHALL be dropped.

#### Scenario: Closing the aisle
- **GIVEN** a route through an aisle is shown
- **WHEN** the operator moves a shelf so that the aisle is closed
- **THEN** the old path disappears and either a new path or "Kein Weg zwischen A und B" is shown for the new geometry

#### Scenario: Fast drag
- **GIVEN** a large layout
- **WHEN** the operator drags an element and several inputs follow quickly
- **THEN** only the result for the last input is shown

### Requirement: The route rule is checked by a shared fixture
The repository SHALL contain `admin-ui/src/editor/fixtures/route-preview-vectors.json` with the schema name `indooro-route-preview-vectors/1`, at least eight hand-derived cases (open room straight and diagonal, detour, one-cell gap, enclosed target, same cell, start on a blocked cell, a tie), each with expected status, length, turns, cost, and a path only where the minimum-cost path is unique. The TypeScript module SHALL pass every case in `npm test`. A rule change SHALL change the fixture and the module together.

#### Scenario: Fixture runs in CI
- **GIVEN** the merged change
- **WHEN** `npm test` runs in `admin-ui`
- **THEN** every case of the fixture passes

#### Scenario: Wrong expectation fails
- **GIVEN** a changed turn penalty in the module
- **WHEN** `npm test` runs
- **THEN** at least one case fails and names its id

### Requirement: Editor keeps unsaved changes in a local draft
The layout editor SHALL keep the unsaved layout document in the browser's `localStorage` under a key that contains
the editor scope (the store id, or `legacy` for the global layout editor) while the document differs from the last
saved one, SHALL write it no later than 1.5 seconds after the last change and immediately when the page is hidden
or closed, and SHALL remove it when the document equals the saved one. The local draft SHALL contain only the
layout document, the time of writing and a signature of the document the editor was loaded with. The editor SHALL
NOT send the local draft to the server.

#### Scenario: Edit is written after the debounce
- **GIVEN** the editor is open for store `store-1` with a saved layout
- **WHEN** the operator moves a shelf and waits 2 seconds
- **THEN** `localStorage` holds exactly one record under the store-1 key whose document contains the moved shelf
- **AND** the header shows "Lokal gesichert" with the time of the write

#### Scenario: Saving removes the local draft
- **GIVEN** a local draft exists for the open store
- **WHEN** the operator presses "Entwurf speichern" and the server confirms
- **THEN** the record is removed and the header shows "Gespeichert"

#### Scenario: Undo back to the saved state removes the local draft
- **GIVEN** the operator moved a shelf and a local draft exists
- **WHEN** the operator undoes the move so that the document equals the saved one
- **THEN** the record is removed

#### Scenario: Page is hidden before the debounce elapsed
- **GIVEN** the operator changed a label less than 1.5 seconds ago
- **WHEN** the page becomes hidden or is closed
- **THEN** the record already contains the changed label

### Requirement: Editor offers to restore a local draft after a reload
The layout editor SHALL show a non-modal notice with the time of the draft and the actions "Wiederherstellen" and
"Verwerfen" when it opens and a valid local draft for its scope exists whose document differs from the loaded
document, and SHALL NOT change the document, write, or remove the record until the operator chooses. Restoring
SHALL replace the document as one undoable step, SHALL leave the editor in the unsaved state and SHALL NOT call the
API. Discarding SHALL remove the record. A record whose document equals the loaded document, is older than 30 days,
has an unknown format or fails the import validation SHALL be removed without a notice.

#### Scenario: Restore after reload
- **GIVEN** the operator moved a shelf, waited for the local write and reloaded the page
- **WHEN** the editor has loaded
- **THEN** the notice "Nicht gespeicherte Änderungen vom" with the time is shown and the shelf is still at its saved position
- **WHEN** the operator presses "Wiederherstellen"
- **THEN** the shelf is at the moved position, the header shows "Ungespeicherte Änderungen", no layout save request was sent and "Rückgängig" restores the saved position

#### Scenario: Discard
- **GIVEN** the restore notice is shown
- **WHEN** the operator presses "Verwerfen"
- **THEN** the notice disappears, the record is removed and the document is unchanged

#### Scenario: Nothing is overwritten while the notice is pending
- **GIVEN** the restore notice is shown and the operator has not decided
- **WHEN** the operator edits an element
- **THEN** the stored record still holds the older draft until the operator restores or discards it

#### Scenario: Server version changed since the draft
- **GIVEN** a local draft whose base signature differs from the signature of the loaded document
- **WHEN** the notice is shown
- **THEN** it also states that the saved version changed since the draft was written

#### Scenario: Expired or corrupt record
- **GIVEN** a record older than 30 days, or a record whose JSON is invalid, or whose document has a grid size of 0
- **WHEN** the editor opens
- **THEN** no notice is shown and the record is removed

### Requirement: Editor works when local storage is unavailable
The editor SHALL keep working with the same behaviour as before this requirement when `localStorage` cannot be read
or written (blocked, private window, quota exceeded) or when the serialized local draft exceeds 2,000,000
characters, and SHALL show a short status text instead ("Lokale Sicherung nicht verfügbar" or "Lokale Sicherung zu
groß"). A thrown storage error SHALL NOT surface as an unhandled error or block saving, undo or redo.

#### Scenario: Blocked storage
- **GIVEN** `localStorage` throws on every access
- **WHEN** the operator opens the editor and moves a shelf
- **THEN** editing, undo, redo and "Entwurf speichern" work and the header shows "Lokale Sicherung nicht verfügbar"

#### Scenario: Oversized document
- **GIVEN** a document whose serialized local draft is longer than 2,000,000 characters
- **WHEN** the operator makes a change
- **THEN** no record is written and the header shows "Lokale Sicherung zu groß"

### Requirement: Discarding changes on purpose removes the local draft
When the operator confirms the "Ungespeicherte Änderungen verwerfen?" prompt of the "Zurück" action, the editor SHALL
remove the local draft of its scope before leaving.

#### Scenario: Leave and discard
- **GIVEN** unsaved changes and a local draft
- **WHEN** the operator presses "Zurück" and confirms
- **THEN** the record is removed and the next editor load shows no restore notice

### Requirement: Imported layouts are saved only as drafts
`POST /api/stores/{storeId}/layout/versions` SHALL accept the optional field `importSource` (`kind` one of `SVG` or `RASTER_TRACE`, with `PDF` allowed only once the optional later stage is implemented; `fileName` at most 150 characters; `sha256` 64 hexadecimal characters; `proposalCount` and `acceptedCount` non-negative integers). When `importSource` is present the server SHALL reject `activate` null or true with HTTP 400, SHALL store the version as DRAFT, SHALL NOT archive or change the active version, and SHALL write an audit entry that states the import source. A malformed `importSource` SHALL be answered with HTTP 400 and nothing SHALL be stored. Requests without `importSource` SHALL behave as before.

#### Scenario: Activation attempt with import source
- **GIVEN** a store without an active layout
- **WHEN** a client saves a layout with `importSource` and `activate` omitted
- **THEN** the response is HTTP 400 and no version is created

#### Scenario: Draft with import source
- **GIVEN** a store with an active version 3
- **WHEN** a client saves with `importSource` and `activate=false`
- **THEN** version 4 is created as DRAFT, version 3 stays ACTIVE and the audit log names file name and SHA-256

#### Scenario: Legacy client
- **WHEN** a client saves without `importSource` and with `activate` omitted for a store without active layout
- **THEN** the version is activated as before

### Requirement: Every layout publication is recorded
The system SHALL append one publication record for each activation of a store layout version that changes which version is ACTIVE, whether it happens through `POST /api/stores/{storeId}/layout/versions/{layoutId}/activate` or through a save with an effective activation. A record SHALL contain the store, the activated version id and number, the replaced ACTIVE version id and number (null when there was none), the kind `PUBLISH` or `ROLLBACK`, an optional note of at most 500 characters, the acting role and label and the time. The kind SHALL be `ROLLBACK` when the activated version had status ARCHIVED before the call and `PUBLISH` otherwise. Records SHALL NOT be updated or deleted by the application. The record SHALL be written in the same transaction as the status change.

#### Scenario: First publish of a draft
- **GIVEN** a store with ACTIVE version 3 and DRAFT version 4
- **WHEN** an authorised admin activates version 4 with the note "Regal 7 verschoben"
- **THEN** version 4 is ACTIVE, version 3 is ARCHIVED, and one record exists with kind `PUBLISH`, version 4, replaced version 3, the note and the actor

#### Scenario: Rollback
- **GIVEN** ACTIVE version 4 and ARCHIVED version 3
- **WHEN** an authorised admin activates version 3
- **THEN** one record exists with kind `ROLLBACK`, version 3, replaced version 4

#### Scenario: Save with activation is recorded
- **WHEN** a layout is saved with `activate` true over an ACTIVE version 2
- **THEN** a record of kind `PUBLISH` exists for the new version with replaced version 2 and the change note as note

#### Scenario: Failed activation writes nothing
- **GIVEN** a draft that fails the activation validation
- **WHEN** it is activated
- **THEN** the request answers 400, no record is written and the ACTIVE version is unchanged

### Requirement: Publishing can require that the live version is still the one the editor saw
The activate operation SHALL accept an optional request body with `expectedActiveLayoutId` and `note`. When `expectedActiveLayoutId` is present and differs from the id of the store's current ACTIVE version, or the store has no ACTIVE version, the system SHALL answer HTTP 409 with an error text starting `PUBLISH_BASE_CONFLICT:` and SHALL NOT change any version or write any record. When the body or the field is absent the system SHALL not perform this check. A `note` longer than 500 characters SHALL be rejected with HTTP 400.

#### Scenario: Stale editor
- **GIVEN** an editor loaded when version 3 was ACTIVE, and another admin has since published version 4
- **WHEN** the first editor activates its draft with `expectedActiveLayoutId` of version 3
- **THEN** the answer is 409 `PUBLISH_BASE_CONFLICT`, version 4 stays ACTIVE and no record is written

#### Scenario: Matching precondition
- **WHEN** the activate call carries the id of the current ACTIVE version
- **THEN** the activation succeeds

#### Scenario: Legacy call without body
- **WHEN** a client activates a version with no request body
- **THEN** the activation behaves as before this change

#### Scenario: Note too long
- **WHEN** the note has 501 characters
- **THEN** the answer is 400 and nothing is written

### Requirement: Activating the active version changes nothing
Activating a version that is already ACTIVE SHALL answer HTTP 200 with that version, SHALL NOT change `activatedAt`, SHALL NOT write a publication record or an audit entry, and SHALL NOT evaluate `expectedActiveLayoutId`. The mobile layout ETag of the store SHALL remain unchanged by such a call.

#### Scenario: Double click
- **GIVEN** version 4 is ACTIVE since 10:00
- **WHEN** an authorised admin activates version 4 again
- **THEN** the answer is 200, `activatedAt` is still 10:00, the number of publication records is unchanged, and `GET /api/mobile/stores/{storeId}/layout/current` returns the same ETag as before

### Requirement: The publication history can be listed
`GET /api/stores/{storeId}/layout/publications` SHALL return the publication records of the store, newest first, limited by the optional `limit` parameter (default 50, at most 200, values below 1 treated as 1), for the roles `admin`, `region-manager`, `store-manager`, `store-editor` and `store-viewer` with access to the store. It SHALL answer 403 outside the caller's store scope and 404 for an unknown store. A store without records SHALL get an empty list.

#### Scenario: Newest first with limit
- **GIVEN** three records
- **WHEN** the list is requested with `limit=2`
- **THEN** the two newest records are returned, newest first

#### Scenario: Other store
- **WHEN** a store manager requests the publications of a store outside their assignment
- **THEN** the answer is 403 and the repository is not read

### Requirement: The mobile layout reflects only the active version
The mobile layout read for a store SHALL be derived from the ACTIVE version only. Saving a draft, restoring a version as draft or listing versions SHALL NOT change the mobile layout response or its ETag.

#### Scenario: Draft save does not leak
- **GIVEN** an ACTIVE version and the mobile layout response with its ETag
- **WHEN** a DRAFT version is saved for the same store
- **THEN** the mobile layout response and ETag are identical to before

### Requirement: The editor shows the publication history and sends the publish precondition
The admin editor route SHALL send `expectedActiveLayoutId` (the id of the ACTIVE version it loaded, omitted when the store has none) and the optional note when it publishes or reactivates a version, SHALL show a German message asking for a reload when the answer is `PUBLISH_BASE_CONFLICT` while keeping unsaved editor content, and SHALL list the publication history with time, version, kind (Veröffentlicht or Zurückgerollt), actor, replaced version and note. The note input SHALL have a visible label.

#### Scenario: Conflict message
- **GIVEN** the publish call answers 409 `PUBLISH_BASE_CONFLICT`
- **WHEN** the user publishes
- **THEN** the page shows the reload hint and the editor content is unchanged

#### Scenario: History panel
- **GIVEN** two records
- **WHEN** the editor route loads
- **THEN** the panel "Veröffentlichungen" shows two rows, newest first, each with kind label and actor

### Requirement: Layout version history shows author, note and size
`GET /api/stores/{storeId}/layout/versions` SHALL return, for every version of the store ordered by version number descending, the existing summary fields and additionally `changeNote`, `createdByLabel`, `createdByRole` and `elementCount` (the number of entries in `layout.elements`, 0 when absent). The added fields SHALL be nullable in the contract and clients that ignore them SHALL keep working. The endpoint SHALL keep requiring a staff role (`admin`, `region-manager`, `store-manager`, `store-editor` or `store-viewer`) with access to the store.

#### Scenario: Summary carries author and note
- **GIVEN** a store with a DRAFT version 3 saved by "Max Muster" with change note "Regal 4 verschoben" and 12 elements
- **WHEN** an authorised admin requests the version list
- **THEN** the entry for version 3 contains `createdByLabel` "Max Muster", `changeNote` "Regal 4 verschoben" and `elementCount` 12

#### Scenario: Version without note
- **GIVEN** a version whose `changeNote` is null
- **WHEN** the list is requested
- **THEN** the entry has `changeNote` null and the request succeeds

### Requirement: A layout version can be restored as a new draft
`POST /api/stores/{storeId}/layout/versions/{layoutId}/restore` SHALL create a new version of the same store with status DRAFT, the next free version number, the layout document and layout name copied from the named version, and a change note that starts with `Wiederhergestellt aus Version N` (N is the source version number) followed by `: ` and the optional request `changeNote` when one is given. The request body is optional; `changeNote` SHALL be at most 1500 characters (HTTP 400 otherwise). The operation SHALL NOT modify any existing version, SHALL NOT change which version is ACTIVE, SHALL be allowed for DRAFT, ACTIVE and ARCHIVED sources, SHALL record the acting role and label, and SHALL write an audit entry for entity `LAYOUT` with action `RESTORE`. It SHALL answer HTTP 201 with the new version as `StoreLayoutResponse` and a `Location` header. It SHALL answer HTTP 404 when the version does not exist in that store, HTTP 403 outside the caller's store scope or role, and HTTP 400 without writing anything when the stored document no longer passes the basic layout document validation. It SHALL be serialised with other saves of the store.

#### Scenario: Restore an archived version
- **GIVEN** a store with ACTIVE version 5 and ARCHIVED version 2
- **WHEN** an authorised admin restores version 2
- **THEN** a new DRAFT version 6 exists with the layout of version 2, the change note "Wiederhergestellt aus Version 2", and version 5 is still ACTIVE and unchanged

#### Scenario: Restore with a note
- **WHEN** an authorised admin restores version 2 with `changeNote` "Rückbau nach Umbau"
- **THEN** the new version's change note is "Wiederhergestellt aus Version 2: Rückbau nach Umbau"

#### Scenario: Version of another store
- **GIVEN** a version id that belongs to a different store
- **WHEN** it is restored through the path of this store
- **THEN** the response is HTTP 404 and no version is created

#### Scenario: Caller without access
- **WHEN** a store manager without access to the store calls restore
- **THEN** the response is HTTP 403 and no version is created

#### Scenario: Stored document fails validation
- **GIVEN** a stored version whose document has no `elements` list
- **WHEN** it is restored
- **THEN** the response is HTTP 400 and the version count is unchanged

#### Scenario: Audit entry
- **WHEN** a restore succeeds
- **THEN** the audit log contains an entry for entity `LAYOUT`, the new version id and action `RESTORE`

### Requirement: Editor route offers history, comparison and restore
The editor route SHALL list the store's versions with number, name, status, author, date, element count and change note, and SHALL offer for each version the actions open, restore as draft and compare. Restore SHALL ask for confirmation that names the source version and states that unsaved editor changes are lost and the active version stays unchanged, and on success SHALL open the new draft in the editor. Compare SHALL show the number and the first 20 ids of elements added, removed and changed between the chosen version and the active version (or the newest draft when no version is active), computed from the two stored documents by element `id`, and whether the grid size differs. Failures SHALL be shown as a message with `role="alert"`; the list SHALL stay usable.

#### Scenario: Restore from the history panel
- **GIVEN** the editor route with versions 1 to 4 listed
- **WHEN** the user confirms "Als Entwurf wiederherstellen" on version 2
- **THEN** the browser opens the editor for a new draft version 5 whose elements equal those of version 2

#### Scenario: Restore declined
- **WHEN** the user cancels the confirmation
- **THEN** no request is sent and the list is unchanged

#### Scenario: Restore fails
- **GIVEN** the server answers 400 or 404 for the restore call
- **WHEN** the user confirms
- **THEN** an alert with the server message is shown and the version list remains visible

#### Scenario: Compare with active version
- **GIVEN** the active version has elements with ids 1 to 10 and version 3 has ids 2 to 11 with element 4 moved
- **WHEN** the user compares version 3 with the active version
- **THEN** the summary shows 1 added (11), 1 removed (1) and 1 changed (4)

### Requirement: Layout version history is bounded per store when retention is configured
When `indooro.retention.layout-versions-per-store` is an integer N greater than 0, the daily retention job SHALL delete, for every store, the layout versions that lie outside the newest N versions of that store (ordered by `version_no`), with these exceptions that SHALL never be deleted: the version with status ACTIVE, and every version referenced by a row of `layout_publications`. Versions of other stores SHALL NOT be affected. With the value 0 (default) the job SHALL NOT delete any layout version. The purge of one store SHALL run in its own transaction under the store lock that save, restore and publish use. No HTTP endpoint SHALL delete a layout version. Version numbers SHALL NOT be reused after a purge.

#### Scenario: Old unpublished versions are deleted
- **GIVEN** a store with versions 1 to 12, version 12 ACTIVE, none published through `layout_publications` except 12, and N = 5
- **WHEN** the retention job runs
- **THEN** versions 8 to 12 remain and versions 1 to 7 are deleted

#### Scenario: Active version outside the newest N is kept
- **GIVEN** a store with versions 1 to 10, version 2 ACTIVE (rolled back), and N = 3
- **WHEN** the retention job runs
- **THEN** versions 2, 8, 9 and 10 remain

#### Scenario: Published version is kept
- **GIVEN** a store with versions 1 to 10, a `layout_publications` row for version 3, version 10 ACTIVE and N = 2
- **WHEN** the retention job runs
- **THEN** versions 3, 9 and 10 remain and the publication row still references version 3

#### Scenario: Fresh restore copy is kept
- **GIVEN** a store with versions 1 to 10, version 10 a DRAFT created by restoring version 1, version 9 ACTIVE and N = 2
- **WHEN** the retention job runs
- **THEN** versions 9 and 10 remain and version 1 is deleted

#### Scenario: Off by default
- **GIVEN** no value configured and a store with 100 versions
- **WHEN** the retention job runs
- **THEN** all 100 versions remain

#### Scenario: Other stores are not touched
- **GIVEN** store A with 12 versions and store B with 3 versions and N = 5
- **WHEN** the retention job runs
- **THEN** store A keeps its newest 5 (plus protected ones) and store B keeps all 3

#### Scenario: Next version number after a purge
- **GIVEN** a purge removed versions 1 to 7 of a store whose newest version is 12
- **WHEN** an admin saves a new version
- **THEN** the new version has number 13

#### Scenario: Purged version is not found
- **GIVEN** version 3 of a store was purged
- **WHEN** a client calls `GET /api/stores/{storeId}/layout/versions/{layoutId}` with its id
- **THEN** the response is 404

#### Scenario: Locked store is skipped
- **GIVEN** the store lock of store A cannot be taken in time and store B has surplus versions
- **WHEN** the retention job runs
- **THEN** store B is purged, store A keeps all rows, and the step is recorded as `FAILED`

#### Scenario: Second run changes nothing
- **GIVEN** the job just purged a store
- **WHEN** it runs again without new saves
- **THEN** the step reports 0 changed rows

### Requirement: Layout editor opens read-only for roles that cannot write
The admin UI SHALL open the store layout editor in a read-only mode when the signed-in role is not allowed to change store data (`store-viewer`, and any unknown or missing role, by deny-by-default). In read-only mode the editor SHALL NOT start any gesture or keyboard action that changes the layout document, SHALL NOT offer save, publish, import, template, element creation, restore or underlay controls, SHALL NOT send any request other than `GET`, and SHALL NOT read, offer or write a local draft. It SHALL show the reason in a visible, announced message. Selection, pan, zoom, JSON export and the read-only analysis views (validation, coverage, reachability, route preview, plan review) SHALL stay available. Roles that can write (`admin`, `region-manager`, `store-manager`, `store-editor`) and the legacy global editor SHALL be unchanged. The backend SHALL remain the only authority for permissions.

#### Scenario: Viewer opens the editor of the assigned store
- **GIVEN** a signed-in `store-viewer` of store A with a layout of two elements
- **WHEN** the viewer opens the layout editor of store A
- **THEN** the plan is shown with both elements, a status message says that the role may only read, and no button "Speichern", "Veröffentlichen", "JSON importieren", "Grundriss importieren" or "Neues Layout" exists

#### Scenario: Drag and keyboard do not change the layout
- **GIVEN** a viewer has selected a shelf in the read-only editor
- **WHEN** the viewer drags the shelf, presses Delete, an arrow key, Ctrl+Z or Ctrl+D
- **THEN** the layout document stays identical to the loaded one, no unsaved-changes indicator appears, and no confirmation dialog opens

#### Scenario: Viewer can still inspect
- **GIVEN** a viewer in the read-only editor
- **WHEN** the viewer selects an element, zooms, pans, exports JSON and opens the route preview
- **THEN** the element's values are shown as text, the view changes, the export contains the loaded layout, and the route preview works

#### Scenario: No write request and no local draft
- **GIVEN** a viewer works in the read-only editor for the whole session
- **WHEN** the page is loaded, used and closed
- **THEN** every request the page sent is a `GET`, and no local draft record exists in the browser storage for the store

#### Scenario: Unknown role is read-only
- **GIVEN** the profile returns a role that the UI does not know
- **WHEN** the editor route renders
- **THEN** the editor is read-only

#### Scenario: Writers and the legacy editor are unchanged
- **GIVEN** a signed-in `store-editor`, `store-manager`, `region-manager` or `admin`
- **WHEN** the user opens the editor of a store they may change, or an `admin` opens the legacy global editor
- **THEN** all editing, save and publish controls behave as before and no read-only message is shown

#### Scenario: Canvas toolbar and inspector offer no edit action
- **GIVEN** a viewer has selected an element in the read-only editor
- **WHEN** the viewer looks at the canvas toolbar, the clipboard row and the inspector
- **THEN** no undo, redo, copy-paste, align, duplicate, rotate or delete button exists, and the inspector shows x, y, width, height, rotation, category and label as text

#### Scenario: A change that slips past the UI is dropped
- **GIVEN** a read-only editor with a loaded layout
- **WHEN** any code path asks the editor state to replace the document (command, undo, redo or import)
- **THEN** the document keeps its loaded value and the history stays empty, while a selection-only change is applied

#### Scenario: Reason is announced
- **GIVEN** a viewer opens the read-only editor with a screen reader
- **WHEN** the page is loaded and the viewer moves focus to the canvas
- **THEN** the message that the role may only read is exposed as a status and as the description of the canvas

#### Scenario: Version list offers no restore to a viewer
- **GIVEN** a viewer on the editor page with two saved versions
- **WHEN** the version list is shown
- **THEN** each row offers "Öffnen" and "Vergleichen" and no "Als Entwurf wiederherstellen", and there is no field for a publication note

