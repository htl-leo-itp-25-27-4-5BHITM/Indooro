## Why

Beacon identity is stored twice and radio configuration is stored nowhere (audit `docs/engineering/audit/03-backend-and-digitalization.md` section 2, hotspot 3; AD-8):

- Table `beacons` (`BeaconEntity`: `beaconCode`, `identityKey`, `uuid`, `major`, `minor`, `notes`, `status`) is the registry. The editor additionally copies `uuid`, `major`, `minor`, `identityKey` and `beaconDbId` into every layout beacon element (`LayoutEditor.tsx` `createAtWorld`), and legacy and planner layouts use a second spelling (`beaconUUID`, `beaconMajor`, `beaconMinor`). The backend reads `beaconDbId` nowhere. This change makes the registry authoritative on the server for the reference the editor already writes.
- `BeaconAdminService.updateBeacon` changes the registry identity and does not touch any layout version, so existing layouts silently keep the old identity until someone re-saves. `StoreLayoutAdminService.validateAssignedBeacons` checks only that the referenced beacon is assigned to the store, not that the identity values agree. `StoreReadinessEvaluator.checkBeaconConsistency` reports `BEACON_IDENTITY_MISMATCH` afterwards.
- The planner and `planImport.ts` write the all-zero placeholder UUID that readiness blocks (`BEACON_UUID_ALL_ZERO`).
- The registry has no measured power at 1 m, TX power, advertising interval, mounting height, battery date or hardware model; `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` asks for them on paper only. The app assumes -72 dBm for every beacon (audit 01).

## What Changes

- Flyway migration (next free version at merge time, `V<next>__beacon_radio_configuration.sql`; `V27` is the latest on `eng/integration` as of 2026-12-07; `V23` is reserved by EP-48): nullable columns `measured_power_dbm`, `tx_power_dbm`, `adv_interval_ms`, `mount_height_m`, `battery_date`, `hardware_model` on `beacons`, with range checks.
- Registry API: radio fields on create and bulk create, new `PATCH /api/beacons/{beaconId}/radio` (explicit replace semantics), fields on `BeaconResponse`; admin beacons page shows and edits them. `PUT /api/beacons/{id}` keeps its meaning.
- Layout beacon elements reference the registry by `beaconDbId`. On save the server canonicalises: it binds elements whose identity matches an active assignment of the store, and drops identity copies of bound elements.
- `GET /api/mobile/stores/{storeId}/layout/current` enriches bound beacon elements at read time with registry identity in the keys the app already reads (both spellings plus `identityKey`, `beaconId`) and with the new radio keys; the ETag includes a registry fingerprint. No change for old app builds.
- One-time binder `POST /api/admin/layout-beacon-binding` (admin, dry run by default) fills `beaconDbId` into stored versions where the identity matches exactly one assigned beacon and reports what it could not bind. A strip mode that removes identity copies runs only after a compatibility window (decision pending).
- Readiness: identity of a bound element is the registry's, so `BEACON_IDENTITY_MISMATCH` and `LAYOUT_BEACON_NOT_REGISTERED` cannot occur for it; new BLOCKING `BEACON_REFERENCE_INVALID` for a reference that is not an active assignment of the store; new WARNING `BEACON_UNBOUND_LEGACY` for unbound elements that still carry an identity copy.
- Planner and plan CSV import create unbound positions (no placeholder UUID); the editor binds positions to registry beacons, with suggestions by planner minor.
- OpenAPI, generated types, docs (`BEACON_STANDARD.md`, `ADMIN_BEACONS_EINTRAGEN.md`, `STORE_DATA_ENTRY.md`).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: layout references registry, read-time enrichment and ETag, save canonicalisation, binder, unbound plan positions, readiness consistency rules (modified), editor placement (modified).
- `admin-platform-management`: beacon radio configuration, validation (modified), beacons page.

## Impact

- Backend: `admin/entity/BeaconEntity.java`, `admin/dto/BeaconDtos.java`, `admin/service/BeaconAdminService.java`, `resource/admin/BeaconAdminResource.java`, `admin/service/StoreLayoutAdminService.java`, `admin/service/MobileStoreService.java`, `service/LayoutEtag.java`, `admin/readiness/StoreReadinessEvaluator.java`, `ReadinessDtos.java`, new `LayoutBeaconResolver.java` and `LayoutBeaconBinder.java`, migration. Contract `openspec/specs/shared-api/openapi.yaml`.
- Admin UI: `BeaconsPage.tsx`, `editor/LayoutEditor.tsx`, `editor/planImport.ts`, `editor/validation.ts`, `api/` types, `readiness.ts`.
- Scripts: `scripts/field/fetch_layout.py` reads the mobile endpoint (identity keys stay present); `scripts/beacon-planner` output format unchanged (placeholder removal happens on import).
- iOS: no change needed; reading `measuredPowerDbm` from the layout is owned by `fix-positioning-pipeline-defects` (EP-04). Parity check `npm run test:swift-layout`.
- Depends on: nothing hard. Sequencing: shares `StoreReadinessEvaluator.java`, `ReadinessDtos.java`, `LayoutEditor.tsx`, `openapi.yaml` and a Flyway version with EP-12, EP-13, EP-15, EP-16; the first change to merge takes the next version number, the others renumber. Active change `optimize-backend-data-access` may touch `MobileStoreService`; rebase.
- Cloud class 1. Rollout needs a database backup and the backend owner's sign-off (AD-8 TEAM, `(Mensch: Team-Entscheid)`).
- Relation to existing changes: extends the archived `add-beacon-consistency-readiness` (permanent spec requirement "Readiness report checks beacon registry consistency") and `add-beacon-placement-planner`; `establish-pilot-field-measurement` defines the beacon standard whose per-beacon record this change finally gives a data model.
- Out of scope: using the radio values in positioning (EP-04, EP-06), battery alarms, firmware or configuration of the physical beacons, TX power recommendations, beacon coordinates in the registry (they stay in the layout), removal of legacy fields from the app decoder.
