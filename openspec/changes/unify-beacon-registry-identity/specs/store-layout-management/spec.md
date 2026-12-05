## ADDED Requirements

### Requirement: Layout beacon elements reference the registry
A layout beacon element SHALL be bound to the beacon registry by `beaconDbId` (the id of a row in `beacons`). The registry row SHALL be the only authority for identity (uuid, major, minor, identity key, code) and radio configuration of a bound element. On every save (draft or activation) the server SHALL resolve each beacon element against the store's active assignments in this order: `beaconDbId`, then a complete identity, then a unique beacon code; a resolved element SHALL get `beaconDbId` and `beaconId` set to the registry code, and its identity copies (`uuid`, `major`, `minor`, `identityKey`, `beaconUUID`, `beaconMajor`, `beaconMinor`) SHALL be overwritten with the registry values. An element that resolves to nothing or to several beacons SHALL stay unbound and unchanged. A `beaconDbId` that is not an active assignment of the store SHALL be kept in a draft and SHALL make activation fail with HTTP 400.

#### Scenario: Save binds a legacy element
- **GIVEN** a store with an assigned beacon `SPAR800-B01` (`uuid:800:1`) and a layout beacon carrying only `beaconUUID`, `beaconMajor` 800 and `beaconMinor` 1
- **WHEN** the layout is saved as draft
- **THEN** the stored element has `beaconDbId` of that beacon, `beaconId` `SPAR800-B01` and the registry identity in both spellings

#### Scenario: Unassigned reference
- **GIVEN** a layout beacon with a `beaconDbId` of a beacon that is assigned to another store
- **WHEN** the layout is activated
- **THEN** the server answers HTTP 400 with "Layout-Beacon ist dieser Filiale nicht zugeordnet"

#### Scenario: Ambiguous legacy element
- **GIVEN** a layout beacon with only a code that matches no assigned beacon
- **WHEN** the layout is saved as draft
- **THEN** the element is stored unchanged without `beaconDbId`

### Requirement: Mobile layout serves registry identity and radio configuration
`GET /api/mobile/stores/{storeId}/layout/current` SHALL serve, for every beacon element that resolves to an active assignment of the store, the registry identity in the keys the app already reads (`beaconId`, `beaconUUID`, `uuid`, `beaconMajor`, `major`, `beaconMinor`, `minor`, `identityKey`) and the non-null radio keys `measuredPowerDbm`, `txPower`, `intervalMs`, `mountHeightM` and `hardwareModel`. Stored layout JSON SHALL NOT be changed by serving it. Unbound elements SHALL be served unchanged. The response shape (`storeId`, `layoutId`, `source`, `fallback`, `layout`) and the fallback layout path SHALL NOT change. The ETag SHALL equal `sha256(layoutId:activatedAt)` when no element is enriched, and SHALL otherwise additionally cover the id and `updatedAt` of every enriched beacon, so that a registry edit, release or archive changes it; `If-None-Match` handling SHALL be unchanged.

#### Scenario: Registry identity edited after activation
- **GIVEN** an active layout whose beacon element is bound to beacon B and a client holding ETag E1
- **WHEN** an admin changes the minor of B and the client requests the layout with `If-None-Match: E1`
- **THEN** the response is 200 with the new minor in `beaconMinor`, `minor` and `identityKey`, and a different ETag

#### Scenario: Store without bound beacons
- **GIVEN** an active layout whose beacon elements are all unbound
- **WHEN** the layout is requested
- **THEN** the ETag equals the value computed from `layoutId` and `activatedAt` alone and the body equals the stored layout

#### Scenario: Radio keys
- **GIVEN** a bound beacon with measured power -62 and interval 500
- **WHEN** the layout is requested
- **THEN** the element contains `measuredPowerDbm` -62 and `intervalMs` 500

#### Scenario: Not-modified path
- **WHEN** the client sends the current ETag
- **THEN** the response is 304 and no enriched copy is built

### Requirement: Existing layouts are bound by a one-time binder
`POST /api/admin/layout-beacon-binding` (role `admin`) SHALL, with `dryRun=true` (default), return per store the counts of scanned versions, elements, already bound, bindable and unbound elements with reasons (`NO_MATCH`, `AMBIGUOUS`, `NOT_ASSIGNED_TO_STORE`, `INCOMPLETE_IDENTITY`, `PLACEHOLDER_UUID`) without writing. With `dryRun=false` and mode `BIND` it SHALL add `beaconDbId` to resolvable elements of the selected versions (default statuses ACTIVE and DRAFT), SHALL NOT change any other key, status or `activated_at`, SHALL write one audit entry per changed version, and SHALL be idempotent. Mode `STRIP`, which removes identity copies of bound elements, SHALL require `confirmWindow=true`. Other roles SHALL receive HTTP 403.

#### Scenario: Dry run
- **GIVEN** an active layout with 25 beacon elements of which 24 match assigned beacons
- **WHEN** an admin calls the endpoint with defaults
- **THEN** the report lists 24 bindable and 1 unbound with its reason and no stored version changes

#### Scenario: Bind and repeat
- **WHEN** the admin runs `dryRun=false` and then runs it again
- **THEN** the second run reports 0 bindable and changes nothing

#### Scenario: Non-admin
- **WHEN** a store manager calls the endpoint
- **THEN** the response is HTTP 403

### Requirement: Plan imports create unbound beacon positions
The editor plan import SHALL create beacon elements with position, `mount`, `notes` and a temporary `planMinor` and SHALL NOT write any placeholder or all-zero UUID, `beaconId` or identity. The editor SHALL offer "Plan-Positionen binden" that suggests, for every unbound position, the assigned and not yet placed beacon whose `minor` equals `planMinor` when exactly one exists, and SHALL apply the confirmed pairs as one undoable step that sets `beaconId` and `beaconDbId` and removes `planMinor`. Unbound positions SHALL be saved as drafts and SHALL block activation.

#### Scenario: Import without placeholder identity
- **GIVEN** a plan CSV with 5 rows
- **WHEN** it is imported
- **THEN** 5 beacon elements without uuid or beaconId exist and `PLACEHOLDER_BEACON_UUID` appears nowhere in the document

#### Scenario: Suggested binding
- **GIVEN** unbound positions with `planMinor` 1 to 5 and assigned beacons with minors 1 to 5
- **WHEN** the user confirms all suggestions
- **THEN** all 5 elements are bound and one undo restores the unbound state

### Requirement: Readiness uses registry identity for bound beacons
The store readiness report SHALL use the registry identity for every layout beacon element that has a `beaconDbId` of an active assignment of the store and SHALL therefore NOT report `BEACON_IDENTITY_MISMATCH` or `LAYOUT_BEACON_NOT_REGISTERED` for it. It SHALL report a BLOCKING finding `BEACON_REFERENCE_INVALID` for a `beaconDbId` that is not an active assignment of the store, and a WARNING `BEACON_UNBOUND_LEGACY` for a beacon element without a resolvable `beaconDbId` that carries an identity or a code. `counts` SHALL include `beaconsWithMeasuredPower`. A missing radio configuration SHALL NOT create a finding.

#### Scenario: Registry edited, layout not re-saved
- **GIVEN** a bound layout beacon whose stored copy has minor 15 and a registry beacon changed to minor 17
- **WHEN** the readiness report is evaluated
- **THEN** it contains no `BEACON_IDENTITY_MISMATCH` for that element

#### Scenario: Reference to a released beacon
- **GIVEN** a bound layout beacon whose beacon was released from the store
- **WHEN** the report is evaluated
- **THEN** it contains BLOCKING `BEACON_REFERENCE_INVALID` with the element id

#### Scenario: Legacy element
- **GIVEN** an unbound element with a complete identity that matches an assigned beacon
- **WHEN** the report is evaluated
- **THEN** it contains WARNING `BEACON_UNBOUND_LEGACY` and no blocking finding because of it

## MODIFIED Requirements

### Requirement: Readiness report checks beacon registry consistency
The store readiness report SHALL compare the beacons registered for the store (table `beacons`, the source of `GET /api/mobile/stores/beacon-identities`) with the beacon elements of the active layout by uuid, major and minor, ignoring case and dashes. For layout beacon elements that are bound to a registered beacon by `beaconDbId` the registry identity SHALL be used and no comparison finding SHALL be produced. It SHALL report as blocking findings: a registered or layout beacon with an all-zero UUID (`BEACON_UUID_ALL_ZERO`), a registered beacon without major or minor (`BEACON_MAJOR_MINOR_MISSING`), two beacons of the store with the same uuid, major and minor (`BEACON_IDENTITY_DUPLICATE`), an unbound layout beacon linked to a registered beacon whose identity differs (`BEACON_IDENTITY_MISMATCH`) and an unbound layout beacon without a registered beacon of the same identity (`LAYOUT_BEACON_NOT_REGISTERED`). A registered beacon that is not placed in the layout SHALL stay a warning. The admin readiness page SHALL show the number of deviations, or state that there are no beacons to compare instead of calling the store consistent.

#### Scenario: Zero UUID in the registry
- **GIVEN** a registered beacon `Indooro5` with UUID `00000000000000000000000000000000`
- **WHEN** the readiness report is evaluated
- **THEN** it contains a blocking finding `BEACON_UUID_ALL_ZERO` with beacon code `Indooro5` and the status is RED

#### Scenario: Layout and registry disagree
- **GIVEN** an unbound layout beacon with identity `…:1:17` linked by code to a registered beacon with identity `…:1:15`
- **WHEN** the readiness report is evaluated
- **THEN** it contains a blocking finding `BEACON_IDENTITY_MISMATCH` for that layout element

#### Scenario: Store without beacons
- **GIVEN** no registered and no placed beacons
- **WHEN** the admin readiness page renders the report
- **THEN** it shows "Keine Beacons zum Vergleichen" and not "stimmen überein"

### Requirement: Admin editor can place beacons in store context
The admin layout editor SHALL support placing beacon elements from the beacons assigned to the selected store so mobile positioning can use the active layout as calibration input. A placed beacon SHALL reference its registry beacon by `beaconDbId`, and the inspector SHALL show the registry identity and radio configuration read-only. The editor SHALL also support placing and binding beacon positions that have no registry beacon yet (plan imports).

#### Scenario: Store editor context loads
- **GIVEN** a store has assigned active beacons
- **WHEN** an authorized user opens `/admin/editor/?storeId=<storeId>`
- **THEN** the editor can show those assigned beacons for placement in the layout

#### Scenario: No free beacon remains
- **GIVEN** all assigned beacons are already used or no eligible beacon is available
- **WHEN** the user tries to add another beacon element
- **THEN** the editor shows an explicit unavailable/empty state

#### Scenario: Placed beacon is bound
- **GIVEN** an assigned beacon is placed by click
- **WHEN** the element is inspected
- **THEN** it carries `beaconDbId` and the inspector shows uuid, major, minor and any radio values from the registry
