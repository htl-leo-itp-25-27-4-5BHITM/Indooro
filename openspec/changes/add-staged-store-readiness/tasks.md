## 0. Preconditions

- [ ] 0.1 Confirm `add-layout-reachability-validation` (EP-12) is merged: `grep -n "SHELF_UNREACHABLE" backend/indooro_server/src/main/java/at/htl/admin/readiness/*.java` finds the code and the report has `reachability.computed`. If not merged, stop.
- [ ] 0.2 Check whether `add-store-release-gate` and `add-store-setup-checklist` are archived (`ls openspec/specs/admin-platform-management/spec.md` contains "New stores stay out of the customer market list"). If yes, change the first requirement of `specs/admin-platform-management/spec.md` of this change into a `## MODIFIED Requirements` entry of that requirement (copy the full text from the permanent spec, replace the sentence "The release SHALL NOT depend on the readiness verdict" by a pointer to the override) and keep the rest as ADDED; validate again.
- [ ] 0.3 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreReadinessEvaluatorTest,StoreReleaseGateTest,StoreLayoutDraftLifecycleTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` for the next free Flyway number (`V20__store_released.sql` is the latest at writing).
- [ ] 0.4 (Mensch: Team-Entscheid) BLOCKER for merge: team confirms the AD-11 workflow change (override for release below `ROUTABLE`, admin only; who may upload field evidence; second-person confirmation yes/no). Record the answers in `design.md` Open Questions. Implementation and review may start before. (Mensch) Decide and version the field accuracy thresholds. Keep the automatic FIELD_VERIFIED transition disabled until the criterion is approved.
- [ ] 0.5 Create branch `eng/add-staged-store-readiness` from `main`; commit small, push often. Rebase on merged EP-14/EP-15 changes to `openapi.yaml`, `ReadinessDtos.java` and the migration folder.

## 1. Tests first

- [ ] 1.1 `ReadinessStageEvaluatorTest` (pure): table-driven cases for decision 1: each code of the data set blocking prevents `DATA_COMPLETE`; `PRODUCT_LIMIT_REACHED` prevents it; each code of `R` prevents `ROUTABLE`; `reachability.computed=false` prevents `ROUTABLE`; warnings never prevent a stage; linearity; `RELEASED` display and `releasedBelowRoutable`; `missing` contents.
- [ ] 1.2 `GeometryFingerprintTest`: label, category, colour, id and element order do not change it; moving a shelf by 0.001 m rounds away, 0.01 m changes it; beacon identity through `beaconDbId` and through copies gives the same value for equal identities. Test staleness after each field radio setting, beacon position or identity and receiver-specific profile revision changes.
- [ ] 1.3 `ReadinessEvidenceServiceTest` with an in-memory store: every origin and payload combination of the field verification requirement (simulated, external, a `synthetic-`/`rehearsal-` file name is not a reason by itself, `simulator` source entry, wrong format, short hash, missing fields), dedup, `EVIDENCE_LAYOUT_NOT_ACTIVE`, revoke, stale reason, tampered row ignored by the stage computation. Test criterion pass, fail and pending, including audited manual confirmation with a required reason only while thresholds are pending.
- [ ] 1.4 Release tests extending `StoreReleaseGateTest`: below, at and above `ROUTABLE`, reason length 9/10/500/501, readiness failure path, audit `after` content, idempotency, archived store 409, non-admin 403, withdraw unchanged.
- [ ] 1.5 Save tests extending `StoreLayoutDraftLifecycleTest`: the four scenarios of the base-version requirement including the rollback case and activation with `baseVersionId`.

## 2. Severity INFO and stage computation

- [ ] 2.1 `ReadinessDtos`: `Severity.INFO`; `ReadinessReport` gets `infoCount`, `reachedStage`, `stage`, `releasedBelowRoutable`, `stages`, `evidence` through a secondary constructor so existing call sites compile; `StoreReadinessEvaluator.report` sorts INFO last and keeps `status` rules.
- [ ] 2.2 `ReadinessStageEvaluator` (pure) implementing decision 1 with the code sets as constants and the evidence validity input; make 1.1 green.
- [ ] 2.3 `GeometryFingerprint` per decision 3; make 1.2 green.
- [ ] 2.4 `StoreReadinessService`: load the store's versions and evidence, compute fingerprint of the ACTIVE version, pass `released`, call the stage evaluator, add `DRAFT_NEWER_THAN_ACTIVE`, `CONCURRENT_DRAFTS` and the four evidence INFO findings only where the stage rule allows; tests in `StoreReadinessServiceProfileTest` style.
- [ ] 2.5 Regression: run the whole `StoreReadinessEvaluatorTest` (48 tests) unchanged and green.

## 3. Evidence persistence and API

- [ ] 3.1 Flyway `V<next>__store_readiness_evidence.sql` per decision 3 (unique `(store_id, kind, payload_sha256)`, index `(store_id, kind, created_at desc)`); entity and repository.
- [ ] 3.2 `ReadinessEvidenceService` with the validation rules of the field verification and coverage requirements, payload size limit 256 KiB, audit entries `READINESS_EVIDENCE`; make 1.3 green. Validate the tested configuration, receiver model, held-out accuracy metrics and criterion. Implement authorised manual confirmation with audit while thresholds are pending.
- [ ] 3.3 `StoreReadinessEvidenceResource` (`POST`, `GET`, `PATCH .../{id}/revoke`) with roles and scope; resource tests for 201/200/400/403/409/422.
- [ ] 3.4 Postgres migration test in the style of `CatalogImportSessionPostgresTest` (skip locally, fail when `CI=true`); if `add-catalog-import-sessions` has not added the Postgres service to `.github/workflows/ci.yaml` yet, add it here.
- [ ] 3.5 Update `openspec/specs/shared-api/openapi.yaml` (report fields, `INFO`, evidence endpoints, release body, `baseVersionId`, 409/422 descriptions) and run `npm run contract:types`, `npm run contract:check` at the repo root.

## 4. Release override and optimistic save

- [ ] 4.1 `StoreAdminService.releaseStore` takes an optional `ReleaseRequest(overrideReason)`; evaluates readiness through `StoreReadinessService` (catch the 503 path as "not computable"); `ReleaseStageException` and the mapper branch with `@JsonUnwrapped` `code` and `stage` (pattern of `CatalogBulkWriteException` in `ApiWebApplicationExceptionMapper`); audit `after` with override data; make 1.4 green.
- [ ] 4.2 `StoreAdminResource.releaseStore` accepts the optional body (empty body stays valid); check that the existing admin-ui call without body still works.
- [ ] 4.3 `LayoutDtos.LayoutSaveRequest.baseVersionId` (optional; EP-13 is merged and `LayoutSaveRequest` already has `importSource` (`LayoutDtos.java:26`) and a four-argument convenience constructor (`LayoutDtos.java:30`): append `baseVersionId` after `importSource` and keep a convenience constructor for existing call sites; OpenAPI `LayoutSaveRequest` already lists `importSource`); `StoreLayoutAdminService.saveLayoutVersion` computes the editable version with the same helper as `getEditorContext` (extract it to one private method) and throws the 409 before any write; make 1.5 green.
- [ ] 4.4 `LayoutDtos.EditorContextResponse` already carries `currentLayout.layoutId`; add nothing else; document that clients use it as `baseVersionId`.

## 5. Admin UI

- [ ] 5.1 `api/readiness.ts`, `readiness.ts`: new types (INFO, stages, evidence, `infoCount`), `groupFindings` returns an `info` group, stage labels in German (`Daten vollständig`, `Routenfähig`, `Abdeckung geplant`, `Im Feld geprüft`, `Freigegeben`); unit tests in `readiness.test.ts`.
- [ ] 5.2 `ReadinessPage.tsx`: stage ladder, evidence list with origin badges and the label "Modellprognose, keine Messung", stale and revoked reasons, INFO group, collapsed admin-only "Nachweis hinzufügen (JSON)" panel with client-side JSON parse and the server errors shown verbatim; Markdown export includes the stage.
- [ ] 5.3 `storeSetup.ts` and `StoreSetupSection.tsx`: stage badge from the report (null when the report did not load); step list and order untouched; update `storeSetup.test.ts` to assert the seven steps are unchanged.
- [ ] 5.4 `StoreDetailPage.tsx`: release dialog (stage, blocking codes, reason field with 10 to 500 character check, sends `overrideReason`), copy changes in the "Kundenansicht" section.
- [ ] 5.5 `editor/LayoutEditor.tsx`: keep `baseVersionId` (from editor context and from each save response), send it with save and publish, conflict dialog with "Neu laden" and "Als neuen Entwurf speichern" (omits the base), unsaved changes kept; unit test for the base-tracking reducer part in `editor.test.ts`.
- [ ] 5.6 Playwright: extend `readiness.spec.ts` (ladder, labels, INFO group), `store-detail.spec.ts` (release dialog), `store-setup.spec.ts` (badge, steps unchanged), `editor-states.spec.ts` or a new `editor-conflict.spec.ts` (409 handling); axe checks.
- [ ] 5.7 `npm run lint`, `npm run typecheck`, `npm run build`, `npm run test:browser`.

## 6. Documentation

- [ ] 6.1 Update `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` (German): the five stages in plain words, what blocks each, what the override means and when to use it.
- [ ] 6.2 Update `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`: release checks the stage; rollout note that already released stores keep their release but show their real stage.
- [ ] 6.3 Document the evidence envelope for EP-17 and EP-18 in `docs/pilot-readiness/operations/` as `READINESS_EVIDENCE.md` (fields, origins, what the server enforces, what it cannot prove).

## 7. Compatibility checks

- [ ] 7.1 Confirm no other consumer breaks on `INFO` or the new fields: `grep -rn "BLOCKING\|WARNING" scripts admin-ui/src api-tests --include='*.py' --include='*.sh' --include='*.ts' --include='*.mjs'` and fix `scripts/ops/pilot_smoke.py`, `smoke_check.sh` and `api-tests` if they switch on severity.
- [ ] 7.2 Run `StoreOnboardingFullRunIT` flow locally (Lokal: Docker, `scripts/ops/full_run/run_full_local.sh`): store reaches `ROUTABLE` on the synthetic market, release works without override; add the assertion to the IT.
- [ ] 7.3 `npm run contract:check` and `scripts/ops/smoke_check.sh` syntax check (`bash -n`).

## 8. Verification and hand-over

- [ ] 8.1 Run `cd backend/indooro_server && ./mvnw -B verify` (OpenSearch and, for 3.4, Postgres as in CI).
- [ ] 8.2 Run `cd admin-ui && npm test && npm run test:browser`.
- [ ] 8.3 Run `npx -y @fission-ai/openspec@1.3.1 validate add-staged-store-readiness --strict` and `validate --all --strict`.
- [ ] 8.4 (Mensch) After rollout, on a test store: attach a `COVERAGE_PLAN` record, check the label and the stage, release below `ROUTABLE` with a reason and find the audit entry.
- [ ] 8.5 Tick completed checkboxes; write the status note in the PR description (migration number, team answers, what EP-17 and EP-18 must send) and push on branch `eng/add-staged-store-readiness`.
