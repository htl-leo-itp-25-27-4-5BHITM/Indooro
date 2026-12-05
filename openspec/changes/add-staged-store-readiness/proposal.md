## Why

"Green" readiness today means only "technically configured" (`docs/pilot-readiness/kit/spar-markt/README.md`, audit `docs/engineering/audit/03-backend-and-digitalization.md` sections 3 and 6.1). Verified:

- `StoreReadinessEvaluator` knows 20 codes with two severities (`ReadinessDtos.Severity`: `BLOCKING`, `WARNING`) and a status RED/YELLOW/GREEN. It cannot say that a store is routable, that its beacon coverage was planned, or that anybody walked the store and compared the result with reality. `docs/engineering/audit/03` finding: GREEN does not imply a route exists, coverage is a radius count without any accuracy statement, no real beacon recording exists in the repository.
- Release is a manual admin button (`StoreAdminService.setReleased`) that explicitly does not depend on readiness (spec of the active change `add-store-release-gate`, "The release SHALL NOT depend on the readiness verdict"). A store with a broken layout can be shown to customers.
- A newer DRAFT than the ACTIVE layout is invisible to readiness (`StoreReadinessService` reads only the active version). `LayoutSaveRequest` has no base version, so two editors can create competing drafts silently (audit 1.2).
- AD-11 decides: add severity INFO and the stages `DATA_COMPLETE`, `ROUTABLE`, `COVERAGE_PLANNED`, `FIELD_VERIFIED`, `RELEASED`; releasing below `ROUTABLE` needs an explicit override with reason in the audit log. AD-9: simulated coverage is never shown as field-verified.

## What Changes

- Severity `INFO` (does not change RED/YELLOW/GREEN); report gets `infoCount`.
- Stage computation in the readiness report: `stage`, `reachedStage` and a per-stage breakdown (`satisfied`, `missing`), each stage defined by an exact code set and evidence rule (design decision 1). `ROUTABLE` consumes the findings of `add-layout-reachability-validation` (EP-12).
- Evidence records: table `store_readiness_evidence`, endpoints to create, list and revoke. Kind `COVERAGE_PLAN` (origin `planner_rule` or `simulated`, always labelled "Modellprognose, keine Messung") and kind `FIELD_VERIFICATION` (origin must be `measured`, recording metadata and hash required). Simulated or external origin is rejected for `FIELD_VERIFICATION` by the API and ignored by the stage computation. Evidence is bound to layout geometry. Field evidence also binds beacon identity, position and radio settings and the positioning-profile revision for its receiver model. It requires a passing accuracy assessment, with audited manual confirmation while team thresholds are pending.
- Release: `PATCH /api/stores/{storeId}/release` accepts an optional `overrideReason`; below `ROUTABLE` (or when the stage cannot be computed) the call answers 409 without it and writes the reason and stage to the audit entry with it. Withdraw and existing released stores are unchanged.
- Layout save: optional `baseVersionId`; a mismatch with the server's current editable version answers 409 `LAYOUT_BASE_CONFLICT`; the editor offers reload or save as new draft. New findings `DRAFT_NEWER_THAN_ACTIVE` (INFO) and `CONCURRENT_DRAFTS` (WARNING).
- Admin UI: readiness page stage ladder with evidence and labels; setup checklist and store detail show the stage; release dialog with override reason.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: severity INFO, stages, evidence, field verification rule, draft findings, base-version conflict.
- `admin-platform-management`: release override, stage display on store detail and setup section.

## Impact

- Backend: `admin/readiness/ReadinessDtos.java`, `StoreReadinessEvaluator.java`, `StoreReadinessService.java`, new `ReadinessStageEvaluator.java`, `GeometryFingerprint.java`, `ReadinessEvidenceService.java` and resource, `admin/service/StoreAdminService.java` (release), `resource/admin/StoreAdminResource.java`, `admin/service/StoreLayoutAdminService.java`, `admin/dto/LayoutDtos.java`, `admin/dto/StoreDtos.java`, migration `V<next>__store_readiness_evidence.sql`, `openspec/specs/shared-api/openapi.yaml`.
- Admin UI: `ReadinessPage.tsx`, `readiness.ts`, `api/readiness.ts`, `storeSetup.ts`, `StoreSetupSection.tsx`, `StoreDetailPage.tsx`, `editor/LayoutEditor.tsx` (base version, conflict dialog).
- Docs: `MARKT_EINRICHTEN.md`, `RELEASE_RUNBOOK.md`.
- Depends on (hard): `add-layout-reachability-validation` (EP-12) merged. Consumers of the evidence API, not part of this change: `evaluate-beacon-plans-by-simulation` (EP-17, kind `COVERAGE_PLAN`) and `add-store-commissioning-walk` (EP-18, kind `FIELD_VERIFICATION`; it defines the commissioning report schema inside `payload.report`). Soft: `unify-beacon-registry-identity` (EP-14): its code `BEACON_REFERENCE_INVALID` joins the data set when present; `extend-recording-format-provenance` (EP-03) for the recording origin vocabulary.
- Shared files: `ReadinessDtos.java`, `StoreReadinessEvaluator.java`, `ReadinessPage.tsx`, `openapi.yaml`, the Flyway folder, `LayoutDtos.java`, `LayoutEditor.tsx`.
- Cloud class 1. Team decision required before merge: the workflow change of AD-11 (`(Mensch: Team-Entscheid)`, BLOCKER for merge).
- Relation to existing changes: extends `add-store-release-gate` (adds an override to its release action; its sentence "release SHALL NOT depend on the readiness verdict" is superseded for stages below `ROUTABLE`) and `add-store-setup-checklist` (shows the stage; its seven steps stay unchanged). Both should be archived first; task 0.2 converts the delta then.
- Out of scope: producing the evidence (EP-17, EP-18), storing raw recordings, hard-blocking release, automatic withdraw of already released stores, changing coverage thresholds.
