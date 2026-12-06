## Context

Verified state:

- `ReadinessDtos`: `Severity {BLOCKING, WARNING}`, `Status {RED, YELLOW, GREEN}`, `ReadinessFinding` (7 fields), `ReadinessCounts`, `ReadinessReport` (storeId, layoutId, layoutVersionNo, radius, status, blockingCount, warningCount, counts, findings, profile, coverageComputed, minBeaconsPerCell, maxLowCoverageShare). `StoreReadinessEvaluator.report` sorts blocking first and derives the status.
- The 20 codes: blocking `NO_ACTIVE_LAYOUT`, `ENTRANCE_COUNT`, `NO_SHELVES`, `NO_STORE_PRODUCTS`, `NO_BEACONS`, `PRODUCT_NO_SHELF`, `TARGET_SHELF_WITHOUT_LABEL`, `BEACON_UUID_ALL_ZERO`, `BEACON_MAJOR_MINOR_MISSING`, `BEACON_IDENTITY_DUPLICATE`, `BEACON_IDENTITY_MISMATCH`, `LAYOUT_BEACON_NOT_REGISTERED` (12); warnings `GRID_SIZE_IMPLAUSIBLE`, `PRODUCT_LIMIT_REACHED`, `DUPLICATE_PRODUCT_ID`, `SHELF_WITHOUT_PRODUCTS`, `BEACON_WITHOUT_IDENTITY`, `BEACON_ASSIGNED_NOT_PLACED`, `COVERAGE_NOT_COMPUTED`, `LOW_BEACON_COVERAGE` (8).
- `StoreReadinessService.evaluate` loads the ACTIVE version, the store's assigned beacons and own products; `StoreReadinessResource` serves `GET /api/stores/{storeId}/readiness?radius=` for `admin`, `region-manager`, `store-manager` within scope.
- Release: `StoreAdminResource.releaseStore` calls `StoreAdminService.releaseStore` -> `setReleased(storeId, true, "RELEASE", …)`: `requireAdmin`, 409 for archived stores, idempotent, audit via `auditLogService.log("STORE", …)`. No request body. New stores are created unreleased; existing stores stayed released (`V20__store_released.sql`).
- `StoreLayoutAdminService.getEditorContext` picks the editable version: the newest DRAFT when its `versionNo` is greater than the ACTIVE one, else the ACTIVE one. Each save inserts a new row (`nextVersionNo`); the entity has `createdByRole`, `createdByLabel`, `status`, `activatedAt`.
- The error body is `ErrorLogDtos.ApiErrorResponse(status, message, method, path, timestamp, correlationId)`; there is no machine code field (exceptions such as `CatalogBulkWriteException` add fields through `@JsonUnwrapped`).
- Admin UI: `storeSetup.ts` derives seven steps from readiness, mobile layout `fallback`, product list and search; `StoreSetupSection.tsx` renders them; `StoreDetailPage.tsx` has the release buttons (section "Kundenansicht").
- `add-layout-reachability-validation` (EP-12, not merged at writing) adds `SHELF_UNREACHABLE`, `WALKABLE_DISCONNECTED`, `ENTRANCE_NOT_CONNECTED`, `AISLE_TOO_NARROW`, `SHELF_ACCESS_BLOCKED`, `CHECKOUT_NOT_CONNECTED`, `REACHABILITY_NOT_COMPUTED` and `reachability.computed`.

## Goals / Non-Goals

**Goals:**
- A stage that an operator can read, defined by code sets and evidence that a test can check.
- Simulated numbers can never be presented as field-verified.
- Releasing an unroutable store is a conscious, audited act.
- Concurrent layout edits no longer fork silently.

**Non-Goals:**
- Creating coverage or commissioning evidence (EP-17, EP-18), judging the quality of a report beyond the envelope rules.
- Blocking release; AD-11 keeps release available with an override.
- Retrofitting withdrawal of already released stores.

## Decisions

### 1. Stage definitions (exact)

Let `F` be the findings of the report and `D` the data set: the 12 blocking codes listed in Context plus `BEACON_REFERENCE_INVALID` when `unify-beacon-registry-identity` is merged. Let `R = {SHELF_UNREACHABLE, WALKABLE_DISCONNECTED (BLOCKING instances), ENTRANCE_NOT_CONNECTED}`.

| Stage | Satisfied when |
|---|---|
| `DATA_COMPLETE` | an ACTIVE layout exists, no finding with a code in `D` is BLOCKING, and `PRODUCT_LIMIT_REACHED` is absent (the product scan was complete) |
| `ROUTABLE` | `DATA_COMPLETE` and `reachability.computed` is true and no finding with a code in `R` is BLOCKING |
| `COVERAGE_PLANNED` | `ROUTABLE` and a valid, non-revoked evidence record of kind `COVERAGE_PLAN` exists (decision 3) |
| `FIELD_VERIFIED` | `COVERAGE_PLANNED` and a valid, non-revoked evidence record of kind `FIELD_VERIFICATION` with origin `measured`, receiver model and a passing accuracy assessment exists, or an authorised user confirms that measured evidence with an audited reason while thresholds are pending (decision 3 and 4) |
| `RELEASED` (display) | `store.released` is true and `reachedStage` is at least `ROUTABLE` |

`reachedStage` is the highest satisfied stage from `NONE` to `FIELD_VERIFIED`; stages are linear, a stage never counts when a lower one is not satisfied. `stage` equals `RELEASED` when the display rule holds, otherwise `reachedStage`; a released store below `ROUTABLE` (override or legacy) keeps its real `reachedStage` and the report sets `releasedBelowRoutable=true`. `stages[]` lists each stage with `satisfied`, and `missing` = the blocking codes or the evidence kind that prevent it. Warnings (for example `LOW_BEACON_COVERAGE`, `AISLE_TOO_NARROW`) never prevent a stage.

### 2. Severity INFO

`Severity` gets `INFO` after `WARNING`; the sort is BLOCKING, WARNING, INFO. `status` stays RED if any BLOCKING, YELLOW if any WARNING, else GREEN; INFO never changes it. The report gets `infoCount`. Used by: `DRAFT_NEWER_THAN_ACTIVE`, `COVERAGE_EVIDENCE_MISSING`, `COVERAGE_EVIDENCE_STALE`, `FIELD_EVIDENCE_MISSING`, `FIELD_EVIDENCE_STALE`, each only when the stage below is satisfied (so a store that is not routable is not nagged about field evidence). Clients that switch on severity must handle the new value: `admin-ui` `groupFindings`, generated types, `scripts/ops/pilot_smoke.py` and `smoke_check.sh` if they parse severities (task 7.4 checks).

### 3. Evidence records and validity

Table `store_readiness_evidence` (migration `V<next>__store_readiness_evidence.sql`): `id uuid pk`, `store_id uuid fk`, `kind` (`COVERAGE_PLAN`, `FIELD_VERIFICATION`), `origin` (`planner_rule`, `simulated`, `measured`), `layout_version_id uuid fk`, `geometry_fingerprint` (64 hex), `summary` (≤ 500), `payload jsonb` (≤ 256 KiB), `payload_sha256`, `created_by_role`, `created_by_label`, `created_at`, `revoked_at`, `revoked_by_label`, `revoked_reason`. Unique `(store_id, kind, payload_sha256)`. Persist manual field confirmation with evidence id, actor, reason and timestamp so the evaluator can require it while thresholds are pending.

`POST /api/stores/{storeId}/readiness/evidence` (roles `admin`, `region-manager`, `store-manager` within scope) body `{kind, origin, layoutVersionId, summary, payload}`. The server computes `payload_sha256` and the fingerprint of the referenced version; the referenced version must be the store's ACTIVE version (else 409 `EVIDENCE_LAYOUT_NOT_ACTIVE`). The same hash returns the existing record (200). `GET` lists records with a computed `valid` flag and `staleReason`. `PATCH .../evidence/{id}/revoke` (role `admin`, reason ≥ 10 characters) sets the revoke fields and writes audit. Every action writes an audit entry (`READINESS_EVIDENCE`).

Geometry fingerprint (`GeometryFingerprint`, pure): for every layout element build a line `type|x|y|w|h|rot` with numbers rounded to 3 decimals (`w`,`h`,`rot` empty for beacons, rot 0 default) and for beacons `type|x|y|identity` where identity is the registry identity (`beaconDbId` resolved) or else the identity copy; sort lines lexicographically, join with `\n`, SHA-256 hex. Labels, categories, product positions, colours and element ids are excluded, so editing text does not invalidate evidence, while moving, adding or removing a shelf, wall or beacon does. Evidence is valid when the fingerprint of the ACTIVE version equals the stored fingerprint and it is not revoked; else `staleReason` is `LAYOUT_CHANGED` or `REVOKED`. For field evidence also hash the resolved beacon identity and position, `measuredPowerDbm`, TX power, advertising interval, and active profile revision for the evidence’s receiver model (explicit defaults revision if no profile applies). Verify the tested configuration at attachment. Compare against current registry and profile on read and report `POSITIONING_CONFIGURATION_CHANGED` on a mismatch. Preserve unknown settings as explicit nulls.

`COVERAGE_PLAN`: origin must be `planner_rule` or `simulated` (400 otherwise); payload requires `schema` (string), `tool.name`, `tool.version` and `method`. The server stores the display label "Modellprognose, keine Messung" and the UI shows it next to every such record. EP-17 owns the rest of the payload.

### 4. Field verification rule (never satisfiable by simulation)

`FIELD_VERIFICATION` is accepted only when all hold, else 422 `EVIDENCE_ORIGIN_NOT_MEASURED` or 400 for malformed fields: `origin == "measured"`; `payload.recording.origin == "measured"`; `payload.recording.format` equals `indooro-recording/3` (the origin field exists only from that version, so a `/2` file cannot be attested here); `payload.recording.sha256` is 64 hex; `payload.recording.sessionId` present; `payload.truth.kind` is `marker`, `continuous` or `anchor`; `payload.report.schema` present; `payload.operator` and `payload.device.model` non-blank (≤ 100). The server rejects it with the same 422 when `payload.recording.origin` is `simulated` or `external`, when `payload.recording.source` has a `simulator` entry. The file name is informational only and never decides acceptance or origin (EP-03: "The file name never influences the origin", `recording/README.md`, section Origin resolution). The stage evaluator re-checks `origin == "measured"` and `payload.recording.origin == "measured"` on read, so a row inserted by other means still cannot count. No simulated or external data can create a `FIELD_VERIFICATION` record through any endpoint. Require held-out P50/P90 metre error, correct-aisle and wrong-aisle shares and failure rate. The report states pass/fail against the versioned accuracy criterion, and the server applies the criterion to the submitted metrics. The thresholds are a team decision (Mensch). Until configured, report the criterion as pending and require authorised manual confirmation with a reason, audited with the evidence id, actor, receiver and metrics. Keep a configured failure below `FIELD_VERIFIED`.
Honest limit: the server cannot prove that a recording was physically measured; it enforces labelling, hash and attribution, keeps the actor in the audit log, makes records revocable, and shows "bestätigt von <Label>, <Datum>" in the UI. The raw recording file is not stored here.

### 5. Release override

`PATCH /api/stores/{storeId}/release` accepts an optional JSON body `{ "overrideReason": string }` (10 to 500 characters). After the existing checks (admin, active store) the service evaluates the report (default radius). If `reachedStage` is below `ROUTABLE`, or the report cannot be computed (catalogue 503), then without `overrideReason` the call answers 409 with message `RELEASE_BELOW_ROUTABLE: …` (new `ReleaseStageException` carrying `stage`, mapped with `@JsonUnwrapped` fields `code` and `stage`) and nothing changes; with a valid `overrideReason` the store is released and the audit entry (`STORE`/`RELEASE`) `after` contains `override: {reason, reachedStage, blockingCodes[]}`. At or above `ROUTABLE` an `overrideReason` is ignored. Idempotency and the 409 for archived stores stay. `withdraw` is unchanged. The release does not depend on `COVERAGE_PLANNED` or `FIELD_VERIFIED`.

### 6. Draft findings and optimistic save

- `StoreReadinessService` also loads the store's versions. `DRAFT_NEWER_THAN_ACTIVE` (INFO): a DRAFT with `versionNo` greater than the ACTIVE one exists (message names version number, author label, time). `CONCURRENT_DRAFTS` (WARNING): such drafts exist from at least two distinct `createdByLabel` values.
- `LayoutSaveRequest.baseVersionId` (optional UUID). When present, `saveLayoutVersion` computes the editable version exactly as `getEditorContext` does (newest DRAFT newer than ACTIVE, else ACTIVE, else none) and compares ids; a mismatch answers 409 `LAYOUT_BASE_CONFLICT: …` with the editable version number, author and time, before anything is written. Absent means no check (legacy clients). `activate=true` follows the same rule. The editor sends the id of the version it loaded or last saved, shows a dialog on 409 (reload, or "Als neuen Entwurf trotzdem speichern" which omits `baseVersionId`), and keeps its unsaved changes.

### 7. Admin UI

- `ReadinessPage.tsx`: stage ladder (five steps, satisfied, missing codes or evidence kind), evidence list with origin badge ("Modellprognose, keine Messung" for `COVERAGE_PLAN`, "Feldmessung" only for `FIELD_VERIFICATION` with `measured`), stale and revoked reasons, INFO group, form to attach evidence is not built here (EP-17/EP-18 tools upload; admin may paste JSON in a collapsed "Nachweis hinzufügen (JSON)" panel for admins only).
- `storeSetup.ts` and `StoreSetupSection.tsx`: a stage badge above the steps; the seven steps and their order do not change.
- `StoreDetailPage.tsx` "Kundenansicht": the release dialog shows the stage; below `ROUTABLE` it lists the blocking codes, requires the reason, and sends it; texts in German.

## Risks / Trade-offs

- A released store may show a lower stage than before the rollout (retroactive evaluation); nothing is withdrawn. Communicated in the runbook.
- Fingerprint invalidation after every geometry edit forces re-attaching evidence; labels do not invalidate. The cost is accepted: stale evidence is worse than missing.
- `FIELD_VERIFICATION` attestation relies on human honesty plus audit; a second-person rule is an open question.
- Computing the report during release makes release depend on OpenSearch (503 path): fail-closed to "override needed".
- INFO is a new enum value; strict clients may fail. Checked in task 7.4.
- Optimistic base check can annoy single users after reload races; the escape hatch is explicit.

## Migration Plan

Additive table and optional request fields; deploy backend, then admin-ui (it understands INFO and stages). Existing released stores stay released. Rollback: redeploy previous image; the table is unused by it; a client that sent `overrideReason` simply gets it ignored.

## Test Strategy

- Linux cloud: pure `ReadinessStageEvaluatorTest` (table of finding sets and evidence to stage, including every code of `D` and `R`, warnings not blocking, truncated product scan), `GeometryFingerprintTest` (label edit keeps, move changes, order independent, beacon identity via registry), evidence service tests (every invalid origin and payload combination, dedup, revoke, stale), release tests (below, at and above `ROUTABLE`, 503 path, reason length, audit content, idempotency), save conflict tests (editable version rules incl. rollback case), evaluator tests for the INFO and draft findings; admin-ui unit tests and Playwright (stage ladder, release dialog, conflict dialog); `npm run contract:check`; Postgres migration test as in `add-catalog-import-sessions` (CI service container).
- Local (Mensch): one real store walk to produce the first `FIELD_VERIFICATION` record via EP-18; until then the stage `FIELD_VERIFIED` is never reached in production, which is the expected state.
- Devices: none in this change.

## Definition of Done

- A table-driven test proves each stage rule of decision 1 and that no combination of simulated or external evidence reaches `FIELD_VERIFIED`.
- Release below `ROUTABLE` without reason answers 409 and with reason succeeds and audits stage and codes.
- Two concurrent editor saves: the second gets 409 `LAYOUT_BASE_CONFLICT`.
- OpenAPI and generated types updated; docs updated; `openspec validate add-staged-store-readiness --strict` green.

## Open Questions

- BLOCKER (merge): team confirms the workflow change of AD-11, in particular the override for releases below `ROUTABLE` and who may do it (admin only is implemented). `(Mensch: Team-Entscheid)`
- `(Mensch: Team-Entscheid)` Who may upload `FIELD_VERIFICATION` (store managers as implemented, or admin only), and is a second person's confirmation required?
- `(Mensch: Team-Entscheid)` Fingerprint-based staleness (implemented) or invalidation by any new layout version.
- The commissioning report schema (`payload.report`) and the coverage evidence payload beyond the envelope belong to EP-18 and EP-17; this change validates only the envelope.
