## Context

Verified state:

- `BeaconEntity` (table `beacons`, extends `AuditableEntity` with `id`, `createdAt`, `updatedAt` maintained by `@PrePersist`/`@PreUpdate`): `beaconCode`, `identityKey`, `uuid` (32 hex), `major`, `minor`, `notes`, `status`. `BeaconAssignmentEntity` links a beacon to a store; at most one active assignment per beacon (`uk_beacon_active_assignment`). `BeaconAdminService.updateBeacon` re-derives `identityKey` and does not look at layouts.
- Migrations on `main`: `V1` to `V11`, `V15` to `V22`, `V25` to `V27` (`V12`..`V14` and `V24` do not exist; `V27__store_staff_roles.sql`, EP-49, is the latest on `eng/integration` as of 2026-12-07); the open plan EP-48 reserves `V23`. `quarkus.flyway.migrate-at-start=true` in production, `false` in `%test`.
- Layout beacon element keys read by the app (`Packages/IndooroKit/Sources/IndooroModels/LayoutData.swift` lines 47-50, 105-149): `beaconId` (alias `beaconCode`), `beaconUUID` (alias `uuid`, then `identityKey`), `beaconMajor` (alias `major`), `beaconMinor` (alias `minor`). Unknown keys are ignored by decoding. `beaconDbId` is written by the editor (`LayoutEditor.tsx`) and read by no backend code (grep over `backend/indooro_server/src` finds only the full-run IT writing it). The new work makes the registry authoritative on the server for that existing editor reference.
- Backend validation: `LayoutDocumentValidator.validateBeacon` checks uniqueness and consistency inside one document; `StoreLayoutAdminService.validateAssignedBeacons` (activation only) matches `beaconId`, `beaconCode` or `identityKey` against the store's active assignments; `normalizeLayout` only fills `shopName` and `exportDate`.
- Mobile read path: `MobileStoreService.getCurrentLayoutWithEtag` returns the stored JSON; the ETag is `LayoutEtag.ofActiveLayout(layoutId, activatedAt)`, i.e. independent of the registry. Consumers: iOS, `scripts/field/fetch_layout.py`, customer web.
- Readiness: `StoreReadinessEvaluator.parseElement` reads both spellings and `identityKey`; `AssignedBeacon(beaconId, beaconCode, identityKey, uuid, major, minor)`.
- Editor: `createAtWorld` copies registry identity into the element; `planImport.ts` creates elements with `PLACEHOLDER_BEACON_UUID`, major 1 and id `Indooro<minor>`.

## Goals / Non-Goals

**Goals:**
- Registry row = only authority for identity and radio configuration; a registry edit reaches the app without anybody re-saving a layout.
- Existing app builds, scripts and stored layouts keep working during a defined compatibility window.
- Hardware facts from the beacon standard have a data model.

**Non-Goals:**
- Using radio values in positioning (EP-04, EP-06), battery monitoring, TX recommendations, hardware choice.
- Moving coordinates into the registry (position is a property of the layout, a beacon can be moved by a new layout version).
- Changing store detection endpoints (`by-beacon`, `beacon-identities`).

## Decisions

### 1. Registry columns (AD-8)

Migration (next free version at merge time, file name `V<next>__beacon_radio_configuration.sql`; `V1` to `V27` except `V12`..`V14`, `V23` and `V24` are taken (`V23` is reserved by EP-48); all nullable, additive):

| Column | Type | Check (provisional unless noted) | Layout key served to the app |
|---|---|---|---|
| `measured_power_dbm` | SMALLINT | -127..0 (signed byte of the iBeacon frame) | `measuredPowerDbm` |
| `tx_power_dbm` | SMALLINT | -40..20 | `txPower` |
| `adv_interval_ms` | INTEGER | 20..10240 (Bluetooth advertising interval range) | `intervalMs` |
| `mount_height_m` | NUMERIC(4,2) | 0..10 | `mountHeightM` |
| `battery_date` | DATE | not after current date + 1 day (API check, no DB check) | `batteryDate` |
| `hardware_model` | VARCHAR(80) | no control characters (API check) | `hardwareModel` |

`measuredPowerDbm` is the calibrated RSSI at 1 m advertised in the iBeacon frame; `txPower` is the radio output setting. They are different quantities and both are stored. The mobile layout uses `measuredPowerDbm` as specified by `fix-positioning-pipeline-defects`. Recording metadata has its own schema. The hardware model is unknown today (audit "Unverified assumptions"), so no list of allowed models exists; the field is free text.

### 2. Registry API

- Admin API names: `measuredPowerDbm`, `txPowerDbm`, `advIntervalMs`, `mountHeightM`, `batteryDate`, `hardwareModel`. `BeaconCreateRequest` and `BeaconBulkCreateRequest` accept the six optional fields (bulk: one shared set for the batch). `BeaconResponse` returns them.
- `PATCH /api/beacons/{beaconId}/radio` with body `BeaconRadioRequest` (the six fields; explicit `null` clears) replaces the radio configuration; audit `BEACON/RADIO_UPDATE` with before and after; same role and scope rule as `updateBeacon` (`requireBeaconAccess`). `PUT /api/beacons/{id}` is unchanged and leaves radio fields untouched (a record cannot tell absent from null, so merging into PUT would silently erase values).
- Validation errors answer 400 with German messages; ranges from decision 1.

### 3. Layout reference and canonical form on save

`LayoutBeaconResolver` (pure, constructor takes the store's active assignments) resolves a layout beacon element to an assignment:
1. `beaconDbId` (UUID text) equal to an assignment's beacon id.
2. else complete identity (any spelling, `identityKey` or uuid+major+minor, UUID normalised) equal to exactly one assignment's `identityKey`.
3. else `beaconId` or `beaconCode` equal to exactly one assignment's `beaconCode`.
Zero or several matches: unbound.

`StoreLayoutAdminService.saveLayoutVersion` (draft and activation) runs the resolver inside `normalizeLayout`: bound elements get `beaconDbId` and `beaconId` = registry code, and their identity copies (`uuid`, `major`, `minor`, `identityKey`, `beaconUUID`, `beaconMajor`, `beaconMinor`) are overwritten with the registry values (refresh, not strip, during the compatibility window). An element with `beaconDbId` that is not an active assignment of this store: draft keeps it, activation fails with 400 "Layout-Beacon ist dieser Filiale nicht zugeordnet" (existing message). Unbound elements keep their legacy content. `activateLayoutVersion` for an existing version applies the same activation check but does not rewrite stored JSON.

### 4. Read-time enrichment and ETag

- `MobileStoreService`: load the store's active assignments (one indexed query, `listActiveByStoreId`), resolve every beacon element, and for bound elements set `beaconId`, `beaconUUID`/`uuid`, `beaconMajor`/`major`, `beaconMinor`/`minor`, `identityKey` from the registry (both spellings, so the app finds whichever it prefers), plus `measuredPowerDbm`, `txPower`, `intervalMs`, `mountHeightM`, `hardwareModel` when non-null. `batteryDate` is not served. Unbound elements are returned unchanged. The stored JSON is never mutated (deep copy, only when at least one element is bound; the copy is built only for a 200 response, not for 304).
- ETag: with no bound element the value stays `LayoutEtag.ofActiveLayout(layoutId, activatedAt)` (clients are not forced to refetch). With bound elements: `sha256(layoutId + ":" + activatedAt + "|" + join(sorted by beacon id: beaconId + "@" + updatedAt))` over the beacons that were enriched. A registry edit, release or archive of a bound beacon therefore changes the ETag.
- The default fallback layout path (`DEFAULT`) is unchanged.
- Response shape stays `MobileLayoutResponse{storeId, layoutId, source, fallback, layout}`; `layout` is free JSON, new keys are additive and ignored by current decoders. `npm run test:swift-layout` and a Swift decode test with an enriched fixture guard this.

### 5. Readiness

- `AssignedBeacon` stays; `parseElement` also reads `beaconDbId`. For an element with a resolvable `beaconDbId` the evaluator uses the registry identity, so `BEACON_IDENTITY_MISMATCH` and `LAYOUT_BEACON_NOT_REGISTERED` cannot be produced for it; they remain for unbound legacy elements.
- New `BEACON_REFERENCE_INVALID` (BLOCKING): `beaconDbId` present but not an active assignment of the store (archived, released, other store, unknown id), `elementId` and `beaconCode` set.
- New `BEACON_UNBOUND_LEGACY` (WARNING): beacon element without resolvable `beaconDbId` that still carries an identity copy or a registry-matching code; message tells the operator to open the editor and bind or to run the binder.
- `BEACON_WITHOUT_IDENTITY` keeps its code; its message says "nicht gebunden" for plan positions. `counts` gets `beaconsWithMeasuredPower` (informational). No finding is created for missing radio data, because no existing store has any and all would turn YELLOW; staged severities are owned by `add-staged-store-readiness` (EP-16).

### 6. Binder

`POST /api/admin/layout-beacon-binding?dryRun=true|false&storeId=&statuses=ACTIVE,DRAFT&mode=BIND|STRIP` (role `admin`, default dryRun true, statuses default `ACTIVE,DRAFT`, mode default `BIND`).
- BIND: for each selected version (batches of 50 versions per transaction) resolve beacon elements like decision 3 against the store's current active assignments; write `beaconDbId` only into elements that resolve; do not change any other key, `activated_at` or `status`; `updated_at` is set; audit `LAYOUT/BIND_BEACONS` per changed version. Idempotent.
- STRIP (only after the compatibility window, `(Mensch: Team-Entscheid)`): remove the identity copies of elements that are bound; requires `confirmWindow=true`.
- Response: per store `{versionsScanned, elementsTotal, alreadyBound, bound, unbound:[{versionId, elementId, reason}]}` with reasons `NO_MATCH`, `AMBIGUOUS`, `NOT_ASSIGNED_TO_STORE`, `INCOMPLETE_IDENTITY`, `PLACEHOLDER_UUID`. Report size is capped at 200 unbound entries per store with a count.
- Stored layout versions are otherwise immutable; this binder is the only sanctioned in-place edit and is limited to adding `beaconDbId` (BIND) or removing copies (STRIP).

### 7. Unbound positions and editor

- `planImport.ts` stops writing the placeholder identity: elements get `type`, position, `mount`, `notes`, a temporary `planMinor` and no `beaconId`, no identity. They are valid drafts, WARNING in readiness, and block activation (`validateAssignedBeacons` requires a reference).
- Editor: inspector shows registry radio data read-only for a bound beacon; new action "Plan-Positionen binden" lists unbound positions with a suggestion (assigned beacon whose `minor` equals `planMinor`, only when exactly one and not yet placed) and applies confirmed pairs as one undoable step (sets `beaconId`, `beaconDbId`, removes `planMinor`). `createAtWorld` keeps picking the first free assigned beacon and sets `beaconDbId`.
- Phase 2 (after the window, `(Mensch: Team-Entscheid)`): editor stops writing identity copies; the validator warns when copies contradict the registry; Phase 3: STRIP run. Not part of the first merge unless the team decides the window length.

### 8. Compatibility window

Phase 1 (this change): all readers keep working with copies; the server keeps copies equal to the registry on save and enriches on read; the binder only adds references. Window length and the minimum iOS build that no longer reads copies are not known; the app already reads the enriched response, so no app change is required for phase 1. Rollback: previous image works with the new columns (nullable, unused) and with extra `beaconDbId` keys.

## Risks / Trade-offs

- Extra query per mobile layout request (hot, anonymous). Mitigation: one indexed query by store id, enrichment only on 200; measure with the existing ETag tests and a local timing note; a short TTL cache is a follow-up only if measured necessary (`optimize-backend-data-access` owns caching).
- ETag now depends on registry timestamps: any edit of a bound beacon (even notes) triggers one refetch per client. Accepted.
- In-place binder edit of stored versions. Mitigation: dry run first, database backup before the production run (`(Mensch)`), idempotent, adds one key only.
- Ambiguity: two assigned beacons with the same code or identity cannot exist (unique indexes), so ambiguity arises only from inconsistent legacy copies; they stay unbound and are reported.
- Radio value ranges are provisional; wrong ranges would reject valid data. They are loosened by a follow-up migration only.
- Two spellings will exist in stored JSON until phase 3. Accepted for the window.

## Migration Plan

1. Merge with column migration; deploy; nothing visible changes except new optional fields. 2. (Mensch) Backup, run binder dry run per store, review `unbound`, run BIND. 3. Operators enter radio data per beacon (hardware model, measured power) from the field protocol. 4. After the window decided by the team: phase 2 and 3. Rollback: redeploy the previous image; columns and `beaconDbId` keys are inert; restore from backup only if the binder wrote unexpected content (it cannot change anything else by construction, verified by test).

## Test Strategy

- Linux cloud: JUnit for resolver, canonicalisation on save, enrichment (both spellings, radio keys, unbound untouched, no mutation of stored JSON), ETag stability for unbound stores and change on registry edit, binder dry run and BIND idempotence, readiness codes, radio validation; `./mvnw -B verify`; admin-ui unit and Playwright tests for the beacons page, plan binding and inspector; `npm run contract:check`; `scripts/field` Python tests unchanged.
- Migration test: Flyway migration applied to a Postgres database in the full-run script (`scripts/ops/full_run/run_full_local.sh`, (Lokal: Docker)); the default unit suite runs without a database.
- macOS/Xcode (Lokal): Swift decode test with the enriched fixture, `npm run test:swift-layout` parity.
- Devices: none.

## Definition of Done

- Every requirement of the delta specs has a named test; enriched fixture decodes in Swift; `StoreOnboardingFullRunIT` still passes with bound beacons and with the legacy copy-only layout.
- Registry change reaches `GET /api/mobile/stores/{id}/layout/current` without re-saving a layout (test) and changes the ETag.
- Binder dry run on the repository layouts documented; production run is a recorded `(Mensch)` step.
- Docs updated; `openspec validate unify-beacon-registry-identity --strict` green.

## Open Questions

- BLOCKER (merge to main): backend owner sign-off for the migration and the binder run, and the target environments for the first run (AD-8 TEAM). `(Mensch: Team-Entscheid)`
- BLOCKER (phases 2 and 3 only): compatibility window length and the minimum app build; until decided the copies stay. `(Mensch: Team-Entscheid)`
- Real value ranges and the beacon hardware model (FSD mentions iBKS USB beacons, UNVERIFIED): provisional checks only until the field protocol (`establish-pilot-field-measurement`) fixes them.
- Whether `batteryDate` should drive a readiness INFO later (EP-16 introduces INFO); not decided here.
