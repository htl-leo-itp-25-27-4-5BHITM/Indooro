## Why

Retention exists in the backend but is scattered, unchecked and undocumented, and two personal-data stores have none. Evidence:

- `DataRetentionJob` (`backend/indooro_server/src/main/java/at/htl/admin/service/DataRetentionJob.java`, 03:15) purges upsell cache (1 day), upsell events (180 days), upsell dismissals (30 days) and legacy layout versions (keep 50). `ErrorLogRetentionJob` (03:30) purges `error_logs` (30 days, 50 000 rows). Properties live under two prefixes in `application.properties` (`indooro.retention.*`, `indooro.error-logs.*`). Both come from archived or existing changes (`optimize-backend-data-access` task 6.5, `harden-platform-security-baseline` task 4.5). No capability spec describes them (`grep -ri retention openspec/specs` finds only a consent sentence in `customer-web-experience`).
- The periods are not validated. `DataRetentionService.executeDelete` computes `now - days`; a value of `0` or a negative number moves the cutoff to now or into the future and deletes every row of the table on the next run. `legacyLayoutVersions` 0 or negative has the same risk.
- Nobody can see the effective periods or whether the jobs ran. A failing step only writes a `WARN` log line (`DataRetentionJob.runStep`).
- `audit_logs` (`V1`, `V16`) stores `actor_label` (user name), `actor_subject` (Keycloak subject) and `before_json`/`after_json`. For `USER_ACCESS` entries these contain user name, e-mail and subject (`AccessAssignmentService.deactivateAssignment` logs `toResponse(...)` before and after). There is no retention.
- `user_access_assignments` (`V4`) keeps `username`, `email`, `keycloak_subject` for ever; deactivation (`PATCH .../deactivate`) only sets `status = DISABLED`.
- There is no data inventory. Facts about what is stored are spread over `docs/specs/TSD.md` (NFR-07: "keine Kunden-ID, keine Positionen im Backend, Upsell-`sessionId = null`"), `docs/audit/CODE_AUDIT.md` (SEC-07, SEC-13, PERF-33), `tools/beacon-lab/README.md` ("Datenschutz und Datenqualität") and `scripts/field/README.md`. The iOS recorder (`NavigationRecorder.swift`, `documentDirectory`) writes recordings with no deletion rule.
- `docs/engineering/audit/03-backend-and-digitalization.md` section 1.2 notes "No retention/prune" for layout versions; layout version pruning of the new history is EP-20's boundary, not this change.

## What Changes

- New capability `data-retention` (backend). A single in-code registry `RetentionPolicy` lists every automatic purge step with id, target table, kind (`DAYS`, `COUNT`, `MAX_ROWS`), effective value and config property. The existing property names and defaults stay.
- Startup validation: each period must be an integer >= 1; the two new opt-in steps accept `0` = off. An invalid value stops the application start with a message naming the property. Existing defaults are valid, so no deployment needs a change.
- `RetentionRunLog` (in memory, last run per step: time, removed rows, `OK`/`FAILED`). Both existing jobs report into it. No new table, no migration.
- Read-only admin endpoint `GET /api/admin/retention` (role `admin`) returns the policy and last runs. German labels. No write endpoint: periods stay deployment configuration.
- Two opt-in steps, default off (value `0`): `audit-actors` (after N days replace `actor_label` by `anonymisiert`, clear `actor_subject`, and for `USER_ACCESS` entries clear `before_json`/`after_json` and reduce `summary` to the action name) and `disabled-access` (after N days since last update, `DISABLED` assignments get `username = 'anonymisiert'`, `email = NULL`, `keycloak_subject = 'anon-<id>'`). Rows are never deleted by these steps.
- `docs/privacy/DATA_INVENTORY.md` (German): every store of data of the system (PostgreSQL tables, OpenSearch index, device files, lab browser storage, field data, logs), what personal data it can hold, source, purpose as engineering fact, retention mechanism and value, deletion path, owner. Legal columns carry the marker `TEAM-ENTSCHEIDUNG` until the team fills them.
- Backend test `DataInventoryCoverageTest`: every table created by a Flyway migration appears in the inventory, and every retention step of the registry appears in the inventory with its property name.

## Capabilities

### New Capabilities

- `data-retention`: validated retention periods, registry, run status, admin read endpoint, opt-in anonymisation, data inventory coverage.

### Modified Capabilities

- None (no existing requirement text changes; `backend-core` and `admin-platform-management` do not mention retention).

## Impact

- Lane: `backend-platform` (defined once in `backlog.yaml` `lanes`, first by EP-46; this change adds no second definition and only names its paths in the lane text: admin/service retention and audit classes, `application.properties`).
- Backend files: `admin/service/DataRetentionJob.java`, `DataRetentionService.java`, `ErrorLogRetentionJob.java` (report results, new steps), new `RetentionPolicy.java`, `RetentionRunLog.java`, `RetentionStartupValidator.java` (all in `at/htl/admin/service/`), new `admin/dto/RetentionDtos.java`, new `resource/admin/RetentionResource.java`, `src/main/resources/application.properties` (two new properties, comments). No Flyway migration.
- Contract: `openspec/specs/shared-api/openapi.yaml` gets `/api/admin/retention` and schemas; generated types `admin-ui/src/api/generated/schema.d.ts` regenerate. Contract rule: one contract change at a time, whatever the lane. No admin-ui page in this change.
- Docs: new `docs/privacy/DATA_INVENTORY.md`; one link line in `docs/pilot-readiness/operations/README.md`.
- Shared files that can conflict: `AuditLogEntity` use and `audit_logs` semantics with EP-48 `add-admin-audit-log` (append-only); `application.properties` with any backend change that adds properties; `openapi.yaml` with other contract changes. EP-46 `add-anonymous-path-analytics` (soft) adds a new store that must get an inventory row and a registry step; this change gives it the mechanism.
- Dependencies: none (`depends_on: []`), soft EP-48, EP-46. Cloud class 1.
- NOT in this change: legal text (privacy notice, legal basis, retention justification, data-subject procedures): team decision TD-15. Deletion or hashing of whole audit rows. Changing the existing default periods. Layout version pruning of EP-20. Device-side deletion of recordings and app files (iOS, `(Lokal: macOS/Xcode)`), browser storage of the lab, recording anonymisation (exists in `scripts/field/anonymize_recording.py`, EP-65 owns further work), OpenSearch product data (no personal data), Keycloak user data (separate system), an admin UI page, server-side backups (`docs/pilot-readiness/operations/BACKUP_RESTORE.md` is documented in the inventory only), Android.
