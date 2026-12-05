## Why

Entering the beacon inventory of a store is a manual, error-prone onboarding step (audit `docs/engineering/audit/03-backend-and-digitalization.md` section 2 and `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md`). Verified today:

- `POST /api/beacons/bulk` (`BeaconAdminResource.bulkCreate`, `BeaconAdminService.bulkCreate`) creates beacons with **one shared UUID and one shared major** for the whole batch; each item carries only `beaconCode` and `minor`. A real inventory (several UUIDs or majors, notes per beacon, vendor export) cannot be loaded with it.
- `bulkCreate` calls `createBeacon` per item inside one transaction and stops at the first failure (`409 "Ein Beacon mit diesem Code existiert bereits."` or `"Diese Beacon-ID ist bereits vergeben."`). The caller learns about one problem per attempt. There is no server-side dry run.
- The only preview is client-side: `BeaconsPage.tsx` `parseBulkBeacons` takes the lines of a text box (`Beacon-Code,Minor`), checks them against the beacons the browser has loaded (`/api/beacons?status=ACTIVE` and `ARCHIVED`), and has no CSV file input. It cannot see a beacon created by someone else a second earlier.
- There is no file format for an inventory. `admin-ui/src/catalogCsv.ts` (`parseCsv`, `decodeCsvBytes`) already reads Excel CSV exports for products; beacons have no equivalent.
- The radio values that belong to an inventory (TX power, advertising interval) have no place in the registry yet; EP-14 (`unify-beacon-registry-identity`, AD-8, TD-1) adds the columns.

## What Changes

- New endpoint `POST /api/beacons/inventory-import` (admin only, like `bulkCreate`): body `{ dryRun, rows[] }`, each row `{ line, beaconCode, uuid, major, minor, notes, txPowerDbm, advIntervalMs }`. The server validates every row with the **existing** identity rules, reports **every** problem at once, and creates the beacons only when `dryRun` is `false` and no row is rejected (all or nothing, one transaction).
- Per-row result classes: `NEW`, `UNCHANGED` (code and identity equal an existing beacon exactly; a re-import of the same file is safe and writes nothing), `REJECTED` with a machine-readable code and a German message (`CODE_MISSING`, `CODE_TOO_LONG`, `CODE_DUPLICATE_IN_FILE`, `CODE_TAKEN`, `UUID_INVALID`, `IDENTITY_INCOMPLETE`, `NUMBER_OUT_OF_RANGE`, `IDENTITY_DUPLICATE_IN_FILE`, `IDENTITY_TAKEN`, `NOTES_TOO_LONG`, `RADIO_OUT_OF_RANGE`) and `WARNING` flags (`RADIO_NOT_STORED`, `UUID_ALL_ZERO`).
- Radio columns `txPowerDbm` and `advIntervalMs` are range-checked (same ranges as EP-14: -40..20 dBm, 20..10240 ms) and echoed, but **not stored** until the registry has the fields (EP-14, TD-1): the row carries the warning `RADIO_NOT_STORED` and the response says so. A final task group (conditional on EP-14) persists them.
- A pure planner class `BeaconInventoryPlanner` (no database, no CDI) holds all rules and is unit-tested; `BeaconAdminService.importInventory` reads existing beacons (active and archived) in one query and applies the plan.
- Admin UI: new panel "CSV-Import" on the beacons page (file input plus paste, template download), reads CSV with `parseCsv`, header mapping with German and English aliases, server preview with a result table (filter by class, row numbers from the file), confirm button enabled only without rejected rows, optional assignment to a store after creation using the existing `assignBeaconsToStore`.
- Contract: `openspec/specs/shared-api/openapi.yaml` and generated types.
- Docs: `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` gets the CSV format.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: ADDED requirement for the beacon inventory import (preview, validation codes, all-or-nothing apply, idempotent re-import).

## Impact

- Backend: new `admin/service/BeaconInventoryPlanner.java`, `admin/dto/BeaconDtos.java` (new records), `admin/service/BeaconAdminService.java` (new method only), `resource/admin/BeaconAdminResource.java` (new method with `@RolesAllowed("admin")`), `admin/repository/BeaconRepository.java` (one query for all codes and identity keys). No migration, no entity change, no change of `createBeacon`, `bulkCreate`, `updateBeacon`.
- Admin UI: new `admin-ui/src/beaconInventoryCsv.ts` (+ test), `admin-ui/src/BeaconInventoryImport.tsx`, a mount line in `BeaconsPage.tsx`.
- Contract: `openspec/specs/shared-api/openapi.yaml`, `admin-ui/src/api/generated/schema.d.ts` and the two copies under `backend/indooro_server/src/main/resources/META-INF/resources/{admin,customer}/types/api.d.ts` (`npm run contract:types`).
- Depends on: nothing hard. Soft EP-14 (radio persistence, task group 6, and the same files: `BeaconAdminService.java`, `BeaconDtos.java`, `BeaconsPage.tsx`, `openapi.yaml`; whichever merges second rebases). Soft EP-49 (beacon create and bulk create stay `admin`; this endpoint follows that rule and gets a method-level `@RolesAllowed("admin")`, which EP-49's reflection test expects of mutating beacon endpoints). Lane `layout` (beacon registry).
- Cloud class 1. Not blocked by TD-1: the change does not touch identity rules (see design decision 1); the radio part is deferred to EP-14.
- Not in this change: updating existing beacons from a file, archiving beacons missing from the file, layout binding or coordinates, radio persistence (EP-14), mount height, battery date, hardware model, XLSX, field-recorder device lists, any change of identity key format, uniqueness rules or the all-zero UUID policy.
