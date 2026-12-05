## ADDED Requirements

### Requirement: Editor imports vector floor plans as reviewable proposals
The layout editor SHALL offer "Grundriss importieren" for users with layout rights for a store. It SHALL accept an SVG file of at most 5 MiB, SHALL read only the subset defined by this capability and SHALL turn rectangles and closed shapes into proposals that the user can accept, reject or change before anything is added to the layout. Parsing SHALL run in the browser; the original file SHALL NOT be uploaded, stored or rendered, and the preview SHALL be drawn from the parsed geometry. Files with other types (PNG, JPEG as import, DXF, DWG) SHALL be rejected with a German message that names the supported formats; PNG and JPEG SHALL stay available as underlay. The same input and settings SHALL always produce the same proposals.

#### Scenario: Import of a generated plan
- **GIVEN** an SVG generated from the demo layout with layers `Regale` and `Wände` and a declared size in millimetres
- **WHEN** the user opens the file, confirms the scale and applies all proposals
- **THEN** every shelf and wall of the demo layout appears as an element within the snap step of its original position and one undo removes all of them

#### Scenario: Unsupported file
- **WHEN** the user selects a `.dxf` file
- **THEN** the import is refused with a message that lists SVG as supported and nothing changes

### Requirement: SVG reading is limited to a defined, hardened subset
The SVG reader SHALL implement its own tokenizer without document type definitions, external entities, network access or script evaluation. It SHALL reject the whole file with a specific error when it contains `<!DOCTYPE`, `<!ENTITY`, an entity reference other than the five predefined ones and numeric character references, `<script`, `<foreignObject`, or unbalanced tags. It SHALL enforce: file at most 5 MiB, at most 50 000 elements, nesting depth at most 32, attribute value at most 1 MiB, at most 200 000 path commands, at most 20 000 candidate shapes and a 10 s time limit enforced by terminating its worker. It SHALL read `rect`, `polygon`, `polyline` (closed only), and `path` with the commands `M m L l H h V v Z z`, the transforms `translate`, `scale`, `rotate`, `matrix`, and the visibility markers `display="none"`, `visibility="hidden"` and `style` with `display:none`. Every other element, path command or transform SHALL be skipped and listed with its count in the diagnostics; the reader SHALL NOT fetch any `href`.

#### Scenario: Entity expansion attack
- **GIVEN** an SVG with a `<!DOCTYPE>` that defines nested entities
- **WHEN** the user opens it
- **THEN** the file is rejected within 1 s with a message naming the DOCTYPE, no proposals are created and no network request is made

#### Scenario: Oversized or deeply nested file
- **GIVEN** a 6 MiB file, and separately a file with 60 nested groups
- **WHEN** the user opens each
- **THEN** each is rejected with its limit named

#### Scenario: Curves
- **GIVEN** a path that uses the command `C`
- **WHEN** the file is read
- **THEN** the shape is not imported and the diagnostics list `UNSUPPORTED_PATH_COMMAND` with a count

### Requirement: Scale comes from a confirmed absolute unit or two reference points
The import SHALL compute metres per drawing unit from the root `width` and `height` in `mm`, `cm`, `m` or `in` together with a `viewBox`; units `px`, `pt`, `pc` and unitless values SHALL NOT be trusted and SHALL require two-point calibration. Two-point calibration SHALL take two picked points and a real distance between 0.5 and 500 m and SHALL reject identical points. In both cases the import SHALL show the resulting plan size in metres and SHALL NOT continue before the user confirms it; a size above 1000 m or below 5 m in any edge SHALL block the import until the scale is changed. The plan SHALL be translated so its minimum x and y is 0, with y pointing down.

#### Scenario: Declared millimetres
- **GIVEN** an SVG with `width="32000mm" height="25000mm"` and a matching `viewBox`
- **WHEN** it is opened
- **THEN** the panel proposes 32,0 × 25,0 m and waits for confirmation

#### Scenario: Unitless plan
- **GIVEN** an SVG without absolute units
- **WHEN** the user marks two corners and enters 20,0 m
- **THEN** the scale is distance divided by drawn length and the plan size is shown for confirmation

#### Scenario: Identical calibration points
- **WHEN** the user picks the same point twice
- **THEN** the calibration is rejected with a message and the scale stays unset

### Requirement: Shapes are classified by documented, deterministic rules
Each shape SHALL be converted to a rectangle only when it has four vertices, orthogonal adjacent edges within 1 degree and opposite edges equal within the larger of 1 % and 0.02 m; other shapes SHALL become proposals of kind `ignore` with reason `NOT_RECTANGLE`. Each proposal SHALL get the kind of the first matching rule: a layer-name rule from an editable table (defaults for shelf, wall, checkout, cooler, freezer, entrance and ignore), then a size rule (long side at least 8 m and short side at most 0.5 m is a wall; long side 1 to 30 m and short side 0.3 to 1.5 m is a shelf; everything else is `ignore` with reason `SIZE_OUT_OF_RANGE`). The proposal SHALL show the rule id. Colour, fill and stroke SHALL NOT influence classification. The thresholds are provisional.

#### Scenario: Layer decides
- **GIVEN** a 6 × 0.9 m rectangle in layer `Kühlung`
- **WHEN** it is classified
- **THEN** its kind is `cooler` with rule `layer:cooler`

#### Scenario: Room outline
- **GIVEN** a 32 × 25 m rectangle in no known layer
- **WHEN** it is classified
- **THEN** its kind is `ignore` with reason `SIZE_OUT_OF_RANGE`

### Requirement: Proposals are snapped to the grid with visible displacement
The import SHALL round each edge of an axis-aligned proposal to the selected step (1 m default, 0.5 m, 0.25 m or off) half up, SHALL give shapes below one step the size of one step, SHALL keep exact size and rotation for rotated shapes, and SHALL normalise rotations within 2 degrees of a multiple of 90 degrees. The panel SHALL show the largest and the mean displacement and SHALL flag every proposal moved by more than half a step.

#### Scenario: Shelf of 0.6 m depth
- **GIVEN** a 0.6 m deep shelf and snapping at 1 m
- **WHEN** the proposal is built
- **THEN** its depth is 1 m and it is flagged when moved by more than 0.5 m

#### Scenario: Snapping off
- **GIVEN** snapping set to off
- **WHEN** the proposal is built
- **THEN** coordinates equal the scaled plan coordinates

### Requirement: Review decides what is added and everything is undoable
The review panel SHALL list every proposal with kind, layer, size in metres, rule id, flags and an accept checkbox, SHALL allow changing the kind, SHALL allow accepting or rejecting by layer or by kind, and SHALL show a preview of accepted shapes over the plan. Proposals of kind `ignore` SHALL be rejected by default. Applying SHALL add all accepted proposals to the editor document as one undoable step, without changing existing elements, SHALL give new elements fresh ids, and SHALL ask for confirmation when the grid must grow. Applying SHALL be refused, with the reason listed, when the merged document violates the editor validation errors, the 5000-element limit or the document size limit.

#### Scenario: Reject a layer
- **GIVEN** 40 proposals, 12 of them in layer `Beschriftung`
- **WHEN** the user rejects that layer and applies
- **THEN** 28 elements are added

#### Scenario: Element limit
- **GIVEN** an editor document with 4900 elements and 200 accepted proposals
- **WHEN** the user applies
- **THEN** the apply is refused and the limit is named

### Requirement: Imported content is saved as a draft and never published by the import
After applying an import the editor SHALL disable "Veröffentlichen" until the document was saved as a draft with `activate=false` and an `importSource` (kind, file name, SHA-256, proposal count, accepted count). The import SHALL NOT assign category, meter, label, access angle, beacons or products; the editor validation SHALL list the shelves that still lack them.

#### Scenario: Publish after import
- **GIVEN** an applied import that is not yet saved
- **WHEN** the user looks at the toolbar
- **THEN** "Veröffentlichen" is disabled with a hint "Import zuerst als Entwurf speichern"

#### Scenario: Save draft
- **WHEN** the user saves
- **THEN** a DRAFT version is created, the active version is unchanged and publish becomes available under the normal confirmation

### Requirement: Shelves can be repeated along a line
The editor SHALL provide a tool that, given two points A and B, a module length 0.3 to 10 m, a depth 0.3 to 3 m and a gap 0 to 2 m, creates `n = floor((|AB| + gap) / (length + gap))` shelf proposals of that size centred on the line with the line's rotation, for 1 ≤ n ≤ 200, and SHALL refuse other values with a message. The proposals SHALL go through the same snapping and review steps.

#### Scenario: Row of 5 modules
- **GIVEN** a line of 12.0 m, module 2.4 m, gap 0
- **WHEN** the tool runs
- **THEN** 5 proposals of width 2.4 m are created

#### Scenario: Too many modules
- **GIVEN** a line that would create 201 modules
- **WHEN** the tool runs
- **THEN** no proposal is created and the limit of 200 is named

### Requirement: Raster plans keep calibration and show the resulting size
The raster underlay SHALL keep its two-point calibration, and after calibration the underlay panel SHALL show the image's size in metres and SHALL warn when it exceeds the layout grid or is outside 5 to 200 m per edge. SVG files SHALL continue to be rejected as underlay.

#### Scenario: Calibrated photo larger than the grid
- **GIVEN** a calibrated underlay of 60 × 40 m and a layout grid of 40 × 40 m
- **WHEN** the panel is shown
- **THEN** it warns that the plan exceeds the grid

### Requirement: Optional vector PDF stage follows the same rules
If the team accepts the PDF dependency, the editor SHALL accept a vector PDF of at most 20 MiB and 20 pages, SHALL read one user-selected page, SHALL read only the path operators `re`, `m`, `l`, `h`, `cm`, `q`, `Q`, SHALL always require two-point calibration, SHALL load the PDF library lazily so the initial bundle is unchanged, SHALL disable script and eval features of the library, and SHALL apply the same classification, snapping, review and draft rules. Without that decision the editor SHALL NOT offer PDF import.

#### Scenario: PDF with curves
- **GIVEN** a vector PDF page with rectangles and a circular column
- **WHEN** the page is read
- **THEN** rectangles become proposals and the circle is listed as unsupported
