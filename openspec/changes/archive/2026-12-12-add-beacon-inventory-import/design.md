## Context

Registry code (verified): `BeaconAdminService.createBeacon` normalises the UUID with `BeaconIdentityUtil.normalizeUuid` (32 hex digits, hyphens allowed), requires major and minor to be both set or both empty (`validateAndNormalizeIdentity`), builds `identityKey = uuid[:major:minor]`, and rejects an existing `beaconCode` (case-insensitive, `BeaconRepository.findByBeaconCode`) or `identityKey` (`findByIdentityKey`) with 409. Database: `beacon_code VARCHAR(60) UNIQUE`, `identity_key VARCHAR(140) UNIQUE`. `bulkCreate` shares uuid and major. `BeaconBulkCreateRequest` and `createBeacon` are `admin` only (`adminAccessService.requireAdmin()`). `admin-ui/src/catalogCsv.ts` reads Excel CSV (separator detection, BOM, Windows-1252 fallback, line numbers).

## Goals / Non-Goals

Goals: load a mixed inventory from one CSV; see all problems before anything is written; safe re-import; same identity rules as today.
Non-goals: update or archive from a file, radio persistence (EP-14), layout binding, store assignment on the server (the UI reuses `assignBeaconsToStore`), XLSX.

## Decisions

1. **No change of identity rules, therefore not TD-1.** Every row goes through the same checks as `createBeacon` (extracted into the planner as pure functions; `BeaconAdminService` keeps its private helpers and `createBeacon` is unchanged). Uniqueness of code and identity key stays as is. A UUID-only identity (no major/minor) stays allowed because `createBeacon` allows it. TD-1 (registry as only source, radio, migration rollout) is about EP-14; this change only adds a way to enter rows. If review decides that a new input path counts as a rule change, the status becomes `blocked-team` with TD-1.
2. **Dry run is the same call with a flag**, not a second endpoint: `dryRun: true` returns the plan and writes nothing; `dryRun: false` recomputes the plan inside the transaction and writes only if no row is `REJECTED`. The UI always previews first; scripts may skip it. Alternative considered: stored import sessions as in EP-15. Rejected here: inventories are small (limit 1000 rows) and beacons have no diff or rollback need beyond "all or nothing".
3. **All or nothing.** One rejected row means nothing is created (response `applied: false`, HTTP 200 with the report; the UI shows it). A uniqueness race between plan and insert surfaces as the existing 409 and rolls back everything. Alternative: partial apply. Rejected: a half-loaded inventory is hard to reason about and re-import would be needed anyway; with `UNCHANGED` a fixed file can simply be re-imported.
4. **Re-import is idempotent.** A row whose normalised code (case-insensitive) and identity key both equal one existing beacon is `UNCHANGED` (also when that beacon is archived; the response row says `existingStatus`). A row whose code matches one beacon and whose identity matches another, or only one of them matches, is `REJECTED` (`CODE_TAKEN` or `IDENTITY_TAKEN`). `notes` of an existing beacon are not compared or changed.
5. **Duplicates inside the file** are detected on normalised values (code lower-cased and trimmed, identity key) and reported on the **later** row, with the line of the first in the message.
6. **Radio fields** `txPowerDbm` (integer -40..20) and `advIntervalMs` (integer 20..10240): optional; out of range or not an integer is `RADIO_OUT_OF_RANGE`. Until EP-14 exists a valid value produces the row warning `RADIO_NOT_STORED` and nothing is written. The ranges are copied from EP-14 design (`unify-beacon-registry-identity`); if EP-14 changes them, task 6.1 aligns. The keys follow EP-14's admin API names (`txPowerDbm`, `advIntervalMs`), TD-8 keeps `measuredPowerDbm` for the reference power, which is not part of this CSV.
7. **UUID_ALL_ZERO** (warning only): readiness blocks the all-zero placeholder UUID later (`BEACON_UUID_ALL_ZERO`); the importer does not reject it (same as `createBeacon`) but flags it, so a template left unchanged is noticed.
8. **Limits:** at most 1000 rows per request, `notes` up to 2000, `beaconCode` up to 60, matching `BeaconDtos`. No separate body limit is configured; 1000 rows stay far below the global `quarkus.http.limits.max-body-size=14M`. More rows: `400` with a German message. CSV parsing happens in the browser (as for products); the server never parses files, only structured rows with the original line numbers, which keeps all messages tied to file lines.
9. **Roles:** `admin` only, like `createBeacon` and `bulkCreate` (EP-49 keeps them admin). Method-level `@RolesAllowed("admin")` plus `adminAccessService.requireAdmin()` in the service for both modes, so even the dry run is admin only (it discloses which codes exist).
10. **Audit:** each created beacon is logged by the same `BEACON/CREATE` entry as `createBeacon` (`auditLogService.log`). No separate batch entry: `audit_logs.entity_id` is `NOT NULL` (`AuditLogEntity`) and a batch has no entity. A dry run and an all-`UNCHANGED` import write no audit row.

## Data shapes

Request `BeaconInventoryImportRequest { boolean dryRun; @NotEmpty @Size(max=1000) List<Row> rows }`, `Row { @NotNull @Min(1) Integer line; String beaconCode; String uuid; Integer major; Integer minor; String notes; Integer txPowerDbm; Integer advIntervalMs }` (string and range checks are done by the planner so that one bad row does not turn the whole call into a validation `400`; only structure and size are Bean Validation).

Response `BeaconInventoryImportResponse { boolean dryRun; boolean applied; int total; int newCount; int unchangedCount; int rejectedCount; List<ResultRow> rows; List<BeaconResponse> created }`, `ResultRow { int line; String beaconCode; String identityKey; String status (NEW|UNCHANGED|REJECTED); String code; String message; List<String> warnings; String existingStatus }`.

CSV (browser): header required, separators `; , tab` (auto), UTF-8 or Windows-1252, canonical columns `beaconCode, uuid, major, minor, notes, txPowerDbm, advIntervalMs`; aliases (case-insensitive, trimmed): `code`/`beacon-code`/`name` for `beaconCode`, `uuid`/`proximity uuid`, `major`, `minor`, `notizen`/`bemerkung` for `notes`, `tx`/`tx power`/`txpower` for `txPowerDbm`, `interval`/`advertising interval` for `advIntervalMs`. Unknown columns are ignored and listed. Missing `beaconCode` or `uuid` column: the import stops before the call.

## Algorithm (planner, pure)

Input: rows, `existing` = list of `(id, beaconCode, identityKey, status)` for all beacons. Build maps `codeLower -> existing`, `identityKey -> existing`. For each row in order: trim code; `CODE_MISSING`/`CODE_TOO_LONG`; normalise uuid (`UUID_INVALID`); major/minor both or none (`IDENTITY_INCOMPLETE`), 0..65535 (`NUMBER_OUT_OF_RANGE`); notes length; radio ranges; compute identity key; file duplicates (`CODE_DUPLICATE_IN_FILE`, `IDENTITY_DUPLICATE_IN_FILE`); against existing: both equal the same beacon, `UNCHANGED`; code exists (`CODE_TAKEN`); identity exists (`IDENTITY_TAKEN`); else `NEW`. The first failing check wins per row; later rows are still evaluated. A rejected row does not reserve its code or identity for duplicate detection in the file.

## Risks / Trade-offs

- Race between preview and apply: apply recomputes inside the transaction and the DB unique constraints are the last guard (409, full rollback).
- Calling `createBeacon` 1000 times would run two lookups per row plus an audit insert; the service therefore builds entities directly from the plan (one query for all existing beacons) and calls `auditLogService.log` per beacon. Acceptable for an admin-only, rare action; measure in the test with 1000 rows (budget: below 10 s on CI, a stated expectation, not a promise).
- Overlap with `bulkCreate` UI: both panels stay; the old shared-UUID form is quick for one box of identical beacons. No removal.

## Migration

None. Rollback: remove the endpoint; created beacons stay normal registry rows.

## Open questions for the team

1. Should an unchanged re-import also update `notes` of existing beacons (would need a separate rule, not done here)?
2. Should the all-zero UUID be rejected instead of warned (would differ from `createBeacon`)?
3. Does the vendor's export use fixed column names the aliases should include? (Needs a sample file; none is in the repository.)
4. Is a new input path for registry rows "identity rules" in the sense of TD-1? Planner view: no, see decision 1. Conservative rule recorded at review: only the radio persistence part (task group 6) touches what TD-1 covers, so it is not started before EP-14 is merged; the import itself stays `ready`.
