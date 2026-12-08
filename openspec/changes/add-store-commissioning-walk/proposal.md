## Why

AD-9 (`docs/engineering/ARCHITECTURE-DECISIONS.md`): beacon positions come from a plan, but the real store differs from the plan (a beacon is dead, moved, swapped with another, mounted with another power, or the shelves attenuate more than assumed). Today nothing turns the one unavoidable site visit into data. Verified state (base `main`):

- The field protocol exists (`docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`): markers `M1..Mn` with known coordinates in `sites/<site>.md`, standing windows of at least 60 s, a walking loop, truth by long press (`truth` line with `marker`). Analysis scripts (`scripts/field/`) report errors per marker and audible beacons per position, but they fit nothing and flag no beacon.
- The grid Bayes estimator (`add-grid-bayes-position-estimator`, EP-06) takes a per-store `StoreRadioProfile` (reference RSSI, exponent, shelf loss, per-beacon reference RSSI) whose defaults are provisional (evidence classes ASM/LIT/EXT, no own measurement). Nothing produces or stores a measured profile, and the backend has no resource for it.
- Store readiness (`StoreReadinessEvaluator`, `GET /api/stores/{storeId}/readiness`) knows layout and beacon findings only. The stage `FIELD_VERIFIED` is defined by `add-staged-store-readiness` (EP-16) but nothing can supply its evidence.
- The recorder writes a `truth` line only on a long press; a QR anchor scan writes none.

This change adds the offline analysis `simlab commission` (runs on Linux, validated on simulated and external data only) and defines the in-store walk that feeds it (devices and humans). It claims no field result: the first real commissioning is an open task of the pilot team.

## What Changes

- New CLI `simlab commission --recording R.jsonl... --validation-recording V.jsonl... --layout L.json --site S.md` with a robust fit (Huber) of reference RSSI, path loss exponent, shelf loss per element and per-beacon offsets from the standing windows at truth markers, bootstrap intervals, a detection fit that treats silence as censored data, and diagnostics per beacon: dead, misplaced, swapped, wrong power, insufficient data.
- Coverage map (cells where fewer than three beacons are predicted audible) and replay accuracy of all strategies on a held-out walk or time-separated held-out segments, with and without the fitted profile, through the benchmark runner and `indooro-replay`.
- Report `indooro-commissioning-report/1` (JSON Schema, JSON plus Markdown) with provenance, a fixed label for origin (`measured`, `external`, `simulated`), a refusal rule for too little data, and an evidence envelope for EP-16.
- Backend: new resource „positioning profile“ per store and receiver model (Flyway migration with the next free version, table, admin write endpoint with explicit activation, public mobile read endpoint under `/api/mobile/stores/{storeId}/positioning-profile`, OpenAPI), kept separate from the layout so the layout stays unchanged.
- iOS: read the active profile and hand it to `gridBayes` as `StoreRadioProfile`; defaults when none exists. Optional DEBUG task: write a `truth` line with `kind: anchor` on QR scan.
- Documentation of the in-store walk: roles, devices, the existing marker protocol, a commissioning checklist, and what the report may and may not claim.

## Capabilities

### New Capabilities

- `store-commissioning`: walk data requirements, model fit and intervals, beacon diagnostics, coverage map, replay accuracy, report format and refusal rule, positioning profile resource and its activation, evidence envelope, labelling of origin.

### Modified Capabilities

- None. `mobile-positioning-navigation` is not changed; the profile is an input of the `gridBayes` estimator defined by EP-06. Readiness stages stay with EP-16.

## Impact

- New: `tools/sim-lab/indooro_sim/commission/*`, `tools/sim-lab/commission/schema/indooro-commissioning-report-1.schema.json`, fixtures and tests, `tools/sim-lab/docs/COMMISSIONING.md`, `docs/pilot-readiness/hardware/COMMISSIONING_WALK.md` (walk plan and checklist). Backend: Flyway migration (next free version; V27 is the latest on `eng/integration` as of 2026-12-07; `unify-beacon-registry-identity` also adds a migration), entity, resource, tests, `api/openapi` update. Swift: profile client and injection (small).
- Dependencies by id (backlog): `add-grid-bayes-position-estimator` (EP-06: `StoreRadioProfile` and the estimator), `add-simulation-lab-core` (EP-08: signal model, scenario catalogue incl. dead, mis-placed and wrong-power beacons, recording writer), `import-external-ble-datasets` (EP-10: UJI data for validation). Soft: `unify-beacon-registry-identity` (EP-14: registry power, layout key). Needs `add-staged-store-readiness` (EP-16) merged only for the task that attaches evidence. Needed in practice and not listed in the backlog: `extend-recording-format-provenance` (EP-03, `truth.kind` and `origin`, arrives through EP-08/EP-10), `add-positioning-strategy-interface` (EP-05, replay strategies, arrives through EP-06) and `add-positioning-benchmark-harness` (EP-09, runner and metrics reused for replay accuracy; without it the replay part is cut to a thin wrapper, see design D9).
- Out of scope: choosing or changing the default strategy, placing beacons (EP-17), automatic activation of a profile, a UI for the report in the editor (a later change; the admin UI only gets a minimal section when the team asks), real measurements, firmware or beacon configuration changes, drift monitoring over time.
- Shared files that can conflict: Flyway version number and `api/openapi` (EP-14, EP-16), `indooro_sim/cli.py` (EP-09, EP-17), `StoreRadioProfile` (EP-06).
- Cloud class 3: model, CLI, schema, backend and tests run on Linux; the walk itself, the iOS profile client and the first real report need people, an iPhone and installed beacons.
