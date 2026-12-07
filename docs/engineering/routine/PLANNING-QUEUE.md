# Planning queue: next OpenSpec changes

Owner's decision of 2026-12-05 (late evening): the program gets much more planned work, so that every run has
enough to do. Planning is done by `sonnet` planner agents of the cloud routine (never by Codex or other providers).
The Android app is out of scope: plan nothing for it.

This file is the list of change **ideas**. An idea is not a fact. The planner verifies every idea against the real
code and the existing changes before writing anything. Rules for the routine: `../CLOUD-ROUTINE.md` section 3b.

## How a planner writes one change

1. Read `../CLOUD-IMPLEMENTATION-GUIDE.md`, `../CHANGE-BACKLOG.md`, `../backlog.yaml`,
   `../ARCHITECTURE-DECISIONS.md` (binding, including the amendments), `../FACTS.md`, the audit sections that
   concern the idea (`../audit/*.md`), and two reference changes for format and depth:
   `openspec/changes/add-catalog-import-sessions/` and `openspec/changes/add-layout-reachability-validation/`.
2. Run `ls openspec/changes openspec/changes/archive openspec/specs` and read every proposal that touches the same
   area. Overlap: narrow the idea and state the boundary under "Impact". Already covered, contradicts a decision
   (AD-x), or not sensible for this code base: do not write it. Set `state: dropped` with the reason in one line.
3. Read the real source files the change touches. Verify every path, class, function, field and command you name.
4. Create `openspec/changes/<change-id>/` with:
   - `proposal.md`: Why (evidence: file paths, audit finding ids), What Changes, Capabilities (real capability
     names from `openspec/specs/`, or a new one), Impact (files, API, migrations, dependencies by EP id, shared
     files that can conflict, cloud class 1-4, what is NOT in the change).
   - `design.md`: context, goals and non-goals, decisions with alternatives, data shapes, algorithms, error cases,
     risks, migration, open questions for the team (name them, do not decide them).
   - `specs/<capability>/spec.md`: `## ADDED|MODIFIED|REMOVED Requirements`, `### Requirement:` with SHALL/MUST,
     each with at least one `#### Scenario:` in GIVEN/WHEN/THEN form. MODIFIED copies the full current
     requirement text from `openspec/specs/<capability>/spec.md` and then changes it.
   - `tasks.md`: `## 0. Preconditions`, then numbered groups with `- [ ] N.M` tasks in implementation order, tests
     first, exact file paths, exact verification commands, a final verification group. Tag tasks that cannot run
     on Linux: `(Lokal: macOS/Xcode)`, `(Gerät: iPhone + Beacons)`, `(Mensch: …)`. No task ticked.
5. Size: one implementation session (about 300-900 changed lines). Larger: split, and add the split-off part to
   this queue as a new idea. Prefer cloud class 1 (implementable and testable on Linux).
6. Data honesty and limits as in `../CLOUD-ROUTINE.md` section 0. No paid services, no new accounts, no secrets.
   New dependencies only with reason, licence and pinned version. Flyway: "next free number at merge time".
7. `npx -y @fission-ai/openspec@1.3.1 validate <change-id> --strict` must pass.
8. Branch `eng/plan-<change-id>` from `eng/integration`, commit `docs(openspec): add <change-id>`, push, PR against
   `eng/integration`. A second planner agent that did not write it reviews: every named path exists, no
   contradiction with AD-x or with another change, scenarios testable, tasks complete. Fix findings, then merge.
9. In the same PR: add the change to `../backlog.yaml` (next free EP number as given below, lane, `depends_on`,
   `soft`, `cloud`, `status: ready` or `ready-after-deps`, or `blocked-team` with a new `team_decisions` entry),
   add one section to `../CHANGE-BACKLOG.md`, and set `state: specified` here.

Unverified partial drafts for EP-20 and EP-23 to EP-30 exist on branch `eng/support-plan-drafts` (written by
another tool, stopped half-way, not reviewed). A planner may use them as raw material. Nothing in them is verified.

## Lanes for new changes

Existing lanes: `../backlog.yaml` → `lanes`. New lanes (add them to `backlog.yaml` with the first change that uses
them): `editor` (admin-ui/src/editor/** only, after EP-12 and EP-13 left the layout lane), `admin-ui` (other
admin-ui pages), `backend-platform` (cross-cutting backend: auth, errors, observability), `backend-shopper`
(mobile API: search, lists, routes, offers), `ci` (.github/workflows/**, test configuration), `docs`
(docs/** outside `routine/`), `field` (scripts/field/**), `contract` (api/openapi, generated types: one change at
a time, whatever the lane). The planner decides the lane from the files the change really touches.

## Queue

`state`: `idea` | `planning <session>` | `specified` | `dropped <reason>`. Take ideas from the top; several
planners work in parallel on different rows. Dependencies are a first guess; the planner corrects them.

| EP | change-id | lane | depends on (guess) | idea | state |
|---|---|---|---|---|---|
| EP-19 | add-layout-underlay-calibration | layout | soft EP-13 | Optional metadata that maps a floor-plan underlay image (pixels) to the fixed 1 m top-left grid (reference points, rotation). No scale field in layout JSON (EP-02, AD-4). Drop if EP-13 covers it. | specified |
| EP-20 | add-layout-save-concurrency-and-history | layout | | Optimistic concurrency on layout save (version or ETag, 409 on conflict), version history with restore, conflict message in the editor. | specified |
| EP-21 | add-catalog-stable-product-key | catalog | EP-15 | Stable product key across imports (EAN/GTIN or retailer key), so re-imports update instead of duplicate and shelf assignments survive. | specified |
| EP-22 | add-belegplan-pdf-catalog-import | catalog | EP-15 | Import of shelf plans (Belegplan) from PDF or table export into an import session with review step. Only with test fixtures the team may use; no invented real documents. | specified |
| EP-23 | add-editor-bulk-editing-and-templates | editor | | Multi-select, move, copy, align in the layout editor; shelf templates (gondola, wall shelf, cooler). | specified |
| EP-24 | add-editor-route-preview | editor | EP-12 | Route preview in the editor between two points with the same routing rules as the app; shows unreachable targets. | specified |
| EP-25 | unify-ble-channel-model | simlab | EP-08 | One BLE channel model (path loss, shadowing, fading) used by simulator, benchmark and lab instead of several copies. | specified |
| EP-26 | add-simulation-sensitivity-studies | simlab | EP-09 | Parameter sweeps (beacon density, TX power, advertising interval, noise) with reports labelled `simulated`. | specified |
| EP-27 | add-motion-simulation-for-pdr | simlab | EP-08 | Simulated step and heading sensor streams with documented noise models for dead-reckoning tests. | specified |
| EP-28 | extend-ci-test-coverage | ci | | CI jobs for components that have tests but no CI job; coverage reports; no weakened gates. | specified |
| EP-29 | add-positioning-lab-headless-cli | beaconlab | soft EP-11 | Command-line entry for the Positioning Lab: replay a recording, write metrics as JSON, usable in CI. | specified |
| EP-30 | fix-engineering-doc-drift | docs | | Documentation that contradicts the code (audit findings): fix, add a link and path check. | specified |
| EP-31 | add-particle-filter-position-estimator | swift | EP-05, EP-06, soft EP-09 (needs to finish) | Particle filter strategy behind the strategy interface, constrained to walkable cells; benchmark comparison with gridBayes. | specified |
| EP-32 | add-map-matching-to-walkable-graph | swift | EP-05, EP-02 | Snap estimated positions to the walkable graph with hysteresis; no jumps through shelves. Boundary to EP-07. | specified |
| EP-33 | add-pdr-fusion-strategy | swift | EP-05, soft EP-27 | Fuse step and heading (pure Swift core, sensor input as protocol) with BLE estimates. Device tasks tagged. | specified |
| EP-34 | add-positioning-quality-indicator | swift | EP-05 | Quality value per estimate (number of beacons, residual, age) in the core API; UI part tagged local. | specified |
| EP-35 | add-device-rssi-offset-calibration | swift | EP-03, EP-05, soft EP-09 | Per-device-model RSSI offset: data format, estimator from recordings, use in the pipeline. Only `simulated` and `external` data until the team measures. | specified |
| EP-36 | add-fingerprint-radio-map-estimator | swift | EP-05, EP-10 | Fingerprint strategy (weighted k-NN on a radio map); radio map built from simulator or commissioning walk. | specified |
| EP-37 | add-positioning-outlier-and-stale-beacon-handling | swift | EP-04 | Robust handling of stale readings, single-beacon spikes and missing beacons; property tests. Check against EP-04 first. | specified |
| EP-38 | optimize-shopping-route-order | backend-shopper | EP-02, EP-12 | Order of the shopping list as a tour (entrance → products → checkout) on the walkable graph: heuristic plus 2-opt, deterministic, time limit. | specified |
| EP-39 | add-reroute-on-deviation | swift | EP-07 | Recalculate the route when the shopper leaves it or an aisle is marked blocked; hysteresis against flapping. | specified |
| EP-40 | add-guidance-instructions-model | swift | EP-07 | Turn instructions as a pure model (German strings, distance, aisle name) for display and VoiceOver; UI part tagged local. | specified |
| EP-41 | add-offline-store-package | backend-shopper | none (soft EP-14, EP-15, EP-21) | Versioned store package (layout, beacons, catalogue excerpt) with ETag and delta check, so the app works without network in the store. | specified |
| EP-42 | improve-product-search-relevance | backend-shopper | | Synonyms, typo tolerance, German compound words, category boost in the OpenSearch query; relevance tests with a fixed judgement list. | specified |
| EP-43 | add-shopping-list-sync-api | backend-shopper | | Server-side shopping lists with sync and conflict rule. Check what exists first; drop if present. | specified |
| EP-44 | add-product-availability-and-relocation | catalog | EP-21 | Mark products as not available or moved; app routes to the new place or skips. | specified |
| EP-45 | add-offers-and-promotion-placements | catalog | EP-21 | Offers with validity period and place in the store; optional stop in the route. | specified |
| EP-46 | add-anonymous-path-analytics | backend-platform | soft EP-47 | Aggregated, anonymous heat map of walked cells per store (k-anonymity threshold, no device id). Admin view as separate idea if large. | specified |
| EP-47 | add-privacy-and-retention-controls | backend-platform | | Retention periods and deletion for telemetry and recordings, documented data inventory. Legal wording is a team task. | specified |
| EP-48 | add-admin-audit-log | backend-platform | | Who changed layout, catalogue, beacons, release state: append-only audit log with admin view. | specified |
| EP-49 | add-store-staff-roles | backend-platform | | Roles per store (owner, editor, viewer). Check the existing auth model first; narrow to the gap. | specified |
| EP-50 | unify-api-error-model | contract | | One error format (problem details) for all endpoints, contract tests, admin-ui error mapping in German. | specified |
| EP-51 | add-backend-observability | backend-platform | | Metrics, structured logs with request id, health checks for dependencies. Local and test only, no deployment change. | specified |
| EP-52 | add-layout-publish-workflow | layout | EP-20, soft EP-16 | Draft and published layout, publish action, rollback to a published version; app reads only published. | specified |
| EP-53 | add-beacon-plan-review-ui | editor | EP-17 | Show the simulated evaluation of a beacon plan in the editor (coverage, weak zones), labelled `simulated`. | specified |
| EP-54 | add-editor-undo-redo-and-autosave | editor | | Undo/redo stack and local draft autosave in the editor. Check what exists; narrow to the gap. | specified |
| EP-55 | improve-admin-ui-accessibility | admin-ui | | Keyboard operation, focus order, labels, contrast; automated axe checks in tests. | specified |
| EP-56 | add-admin-ui-e2e-suite | admin-ui | | Playwright end-to-end flows for store setup, layout edit, import, release, against a local backend. | specified |
| EP-57 | add-store-setup-dashboard | admin-ui | EP-16 | One page per store: readiness stages, open tasks, last changes. | dropped already covered: StoreDetailPage already shows setup steps (add-store-setup-checklist), release (add-store-release-gate), layout versions and store history; stage (EP-16) and complete history (EP-48) extend it. A cross-store overview is a different idea and needs a backend aggregate |
| EP-58 | add-synthetic-store-generator | simlab | EP-08 (soft EP-09) | Generator for plausible supermarket layouts (sizes, aisle patterns) with seeds, for benchmark variety. Labelled synthetic. | specified |
| EP-59 | add-crowd-and-body-shadowing-simulation | simlab | EP-25 | Moving people and body shadowing in the channel model; parameters from cited literature, labelled `simulated`. | specified |
| EP-60 | add-beacon-placement-optimizer | simlab | EP-17 | Search for beacon positions that improve the simulated error under a beacon budget; output as plan proposal. | specified |
| EP-61 | add-benchmark-regression-gate | ci | EP-09 | CI job that runs a small fixed benchmark and fails on regression beyond a tolerance; baseline update is an explicit commit. | dropped already covered by EP-09 add-positioning-benchmark-harness: design D7/D11 and spec requirements (smoke suite gate in .github/workflows/benchmark.yaml, regression-rule.json tolerances, exit 4/5, baseline.json revision + changeReason, CI step baseline-revision-check, all artefacts labelled simulated); the other changes (EP-17, EP-26, EP-29) already point to that gate. A separate gate for other simulated outputs (Lab CLI EP-29, plan-eval EP-17) is better added by those changes or as a new idea once EP-09 is merged |
| EP-62 | add-benchmark-report-generator | simlab | EP-09 | HTML report of benchmark runs (CDF, per-zone error, strategy comparison) with provenance labels on every figure. | specified |
| EP-63 | compare-positioning-technologies-study | docs | EP-09 | Study document: BLE RSSI, BLE direction finding, UWB, Wi-Fi RTT for this use case, from literature with sources; no measurements claimed, no purchase. | specified |
| EP-64 | harden-field-scripts | field | EP-03 | Recording validator (schema, gaps, clock jumps), clear error messages, tests for the field scripts. | specified |
| EP-65 | add-recording-anonymisation-tool | field | EP-03 | Remove or hash device identifiers and names from recordings before sharing; provenance kept. | specified |
| EP-66 | add-beacon-inventory-import | layout | soft EP-14 | Import and validate a beacon configuration list (UUID, major, minor, TX power, interval) as CSV. Blocked by TD-1 if it changes identity rules. | specified |
| EP-67 | add-contract-compatibility-check | contract | | Breaking-change check of the OpenAPI contract in CI against the base branch; versioning rule. | specified |
| EP-68 | add-backend-property-tests | backend-platform | | Property-based tests for layout validation, routing and import parsing (jqwik or the library already used). | specified |
| EP-69 | add-swift-core-property-and-fuzz-tests | swift | EP-01 | Property and fuzz tests for the pure Swift core (parsers, geometry, filters) on Linux. | specified |
| EP-70 | add-routing-and-search-performance-benchmarks | backend-platform | | Repeatable performance benchmarks (routing on large layouts, search) with budget values; no production numbers claimed. | specified |
| EP-71 | add-local-dev-stack | docs | | One command for the local stack (compose file, seed data, README), no secrets in the repository. | specified |
| EP-72 | add-demo-store-seed | backend-platform | EP-02 | Seeded demo store (clearly synthetic) with layout, catalogue and beacons for demos and e2e tests. | specified |
| EP-73 | add-store-entrance-detection | swift | EP-05 | Detect which store the shopper enters from beacon identities and select it; no location permission change without a tagged task. | specified |
| EP-74 | add-ios-offline-store-package-client | swift | EP-41 | iOS client for the offline store package: store, atomic replace, offline search and route, "Stand vom" label. Source: design.md of add-offline-store-package (split-off `add-ios-offline-store-package-client`). `(Lokal: macOS/Xcode)`. | specified |
| EP-75 | add-ios-shopping-list-sync-client | swift | EP-43 | iOS sync engine for server-side shopping lists, conflict handling in the app, migration of the local list. Source: design.md of add-shopping-list-sync-api (iOS excluded there). `(Lokal: macOS/Xcode)`. | specified |
| EP-76 | add-app-path-analytics-collector | swift | EP-46 | App-side collector that sends anonymous walked-cell aggregates to the path-analytics endpoint, opt-in, no per-device id. Source: proposal.md of add-anonymous-path-analytics ("any iOS code" excluded). `(Lokal: macOS/Xcode)`. | specified |
| EP-77 | add-admin-path-heatmap-page | admin-ui | EP-46 | Admin page that draws the k-anonymous heat map of walked cells over the released layout. Source: design.md of add-anonymous-path-analytics ("admin-ui heat map page", separate idea). | specified |
| EP-78 | add-ios-guidance-banner-ui | swift | EP-40 | SwiftUI banner that shows the turn instruction model (German text, distance, aisle name) and accessibility labels. Source: design.md of add-guidance-instructions-model (UI excluded). `(Lokal: macOS/Xcode)`. | specified |
| EP-79 | add-shopper-list-refresh-by-ids | swift | EP-44 | App refreshes list items through the by-ids lookup, skips UNAVAILABLE items in the tour, shows "verlegt". Source: proposal.md of add-product-availability-and-relocation (suggested split-off). `(Lokal: macOS/Xcode)`. | specified |
| EP-80 | add-ios-offer-stop-in-route | swift | EP-45, EP-38 | Show offers in the app and add an optional stop to the route. Source: proposal.md of add-offers-and-promotion-placements (split-off idea, cloud 2). `(Lokal: macOS/Xcode)`. | specified |
| EP-81 | add-store-list-readiness-overview | admin-ui | EP-16, EP-57 | Cross-store readiness column and filter in the admin store list (stage, blocking findings count). Source: design.md of add-store-setup-dashboard / add-staged-store-readiness (single-store only). | specified |
| EP-82 | add-admin-form-error-accessibility | admin-ui | EP-55 | Error association (aria-invalid, aria-describedby, focus on first error) for the Beacons, Products and Categories forms. Source: design.md of improve-admin-ui-accessibility (follow-up for those pages). | specified |
| EP-83 | wire-generated-store-families-into-benchmark-corpus | simlab | EP-58, EP-09 | Add generated store families (synthetic store generator) to the benchmark corpus as a seeded, versioned set. Source: design.md of add-synthetic-store-generator (follow-up edit of EP-09 corpus). | specified |
| EP-84 | add-ci-gates-for-simulated-outputs | ci | EP-61, EP-62 | CI check that regenerated simulated outputs (research results, reports, generated stores) match the committed files. Source: docs/engineering/research/beacon-signal/RESULTS.md and audit 02 section 9 (four generators, no gate). | idea |
| EP-85 | add-read-only-editor-mode-for-viewers | editor | EP-49 | Layout editor in read-only mode for the viewer role: no drag, no save, visible reason. Source: design.md of add-store-staff-roles (viewer role has no editor behaviour). | specified |
| EP-86 | add-backend-integration-tests-with-postgres-in-ci | ci | soft EP-28 | Postgres service in the backend CI job and failsafe plugin so `*IT.java` (UnderlayPostgresIT, StoreOnboardingFullRunIT) run. Source: audit 04 key findings 1 and 2; extend-ci-test-coverage design lists it as open. | specified |
| EP-87 | add-lab-aisle-correctness-metric | simlab | EP-09 | Aisle correctness metric in the Positioning Lab and benchmark output, like the Python tick-CSV one. Source: audit 02 section 9 ("aisle correctness exists only in Python"). | specified |
| EP-88 | add-pdf-page-to-underlay-in-browser | editor | soft EP-13 | Render one PDF page to an image in the browser (PDF.js, pinned, Apache-2.0) as underlay source. Source: audit 03 section 10 item 7 ("PDF page to image in the browser"). Drop if EP-13 covers it. | specified (PR #500) |
| EP-89 | add-ios-offline-store-detection-from-stored-packages | swift | EP-74 | Resolve a heard beacon (UUID, major, minor) to a store from the `beacons` parts of the stored offline packages when `by-beacon` is unreachable (`StoreDetectionBackend` implementation over `OfflinePackageStore`); needs the store summary kept with the package. Source: design.md of add-ios-offline-store-package-client (split-off, `beacons` part stored but unused). `(Lokal: macOS/Xcode)`. | idea |
| EP-90 | add-layout-version-retention | backend-platform | EP-20, soft EP-47, EP-52 | Retention for `layout_versions`: keep the newest N versions per store plus restored and published ones, purge older ones through the EP-47 retention job; no deletion endpoint. Source: "Found, not fixed" of PR 374 ("No retention for layout_versions (restore adds rows)") and open question 3 of the designs of add-layout-save-concurrency-and-history and add-layout-publish-workflow. | specified |
| EP-91 | add-catalog-import-retention-step | backend-platform | EP-47, EP-15 | Eighth retention step for `catalog_import_sessions` with validated configuration (`indooro.retention.catalog-import-days` rejects 0 or negative), registry entry, spec edit. Source: "Found, not fixed" of PR 363 (property not validated, not in the seven-step registry; 0 purges everything). | dropped already covered: commit 1c7961c1 (`fix(privacy): register and validate indooro.retention.catalog-import-days`) is on `eng/integration`: `RetentionPolicy` has `P_CATALOG_IMPORT` in the registry (step `catalog-import-sessions`, eight steps), `validate()` requires >= 1, `RetentionStartupValidator` calls it at start, `RetentionPolicyTest` rejects 0 and -7, the EP-47 spec lists the step, `docs/privacy/DATA_INVENTORY.md` names it |
| EP-92 | make-backend-tests-port-safe | ci | | Backend tests bind fixed ports (8081, OpenSearch 9200/9201), so concurrent runs collide; use random test ports and dev-service ports, make `backend/indooro_server/mvnw` executable (git mode 100644). Source: "Found, not fixed" of PRs 318, 365 and 373. | specified |
| EP-93 | stabilise-admin-ui-browser-tests | ci | EP-56 | Fix the timing-sensitive Playwright test `page-states.spec.ts` ("delayed loading and empty action", heading y position) and make the Chromium path robust against version mismatch (pinned 1.60 wants chromium-1223, images ship 1243); tests and test configuration only, no bundle change. Source: "Found, not fixed" of PRs 347, 357 and 289. | dropped already fixed: commit 7b69157a (page-states waits for the lazy-chunk h1 before measuring) landed after PRs 347/357/289; measured 2026-12-06 `npx playwright test --project=functional page-states.spec.ts -g "delayed loading"` with executablePath /opt/pw-browsers/chromium: 10/10 runs green (7 tests each), and 5/5 runs x 3 repeats at 8 workers under 8 CPU busy loops on 4 cores (105/105 tests); the 1223-vs-1243 mismatch is local only (CI runs `npx playwright install chromium` in ci.yaml admin-ui-browser), at most a 3-line optional env hook like E2E_CHROMIUM_PATH in playwright.e2e.config.ts, too small for a change |
| EP-94 | add-generator-validator-parity-check | simlab | EP-58 | Automatic drift check between the generator's copy of the layout rules and backend `LayoutDocumentValidator` (shared fixture set accepted or rejected identically by both, run in CI). Source: "Found, not fixed" of PR 384 ("drift is not detected automatically"). | specified (PR #489) |
| EP-95 | fix-ops-script-test-discovery | ci | EP-71 | `python3 -m unittest discover -s scripts/ops/tests` fails with six import errors (only the CI form `discover scripts/ops` passes): fix imports so both forms pass, remove the obsolete `version` key of `docker-compose.yml`. Source: "Found, not fixed" of PR 364. | specified |
| EP-96 | improve-search-compound-query-matching | backend-shopper | EP-42 | Query `Erdbeerjoghurt` still misses the top 3 because decompounded sub-words share one token position; Java-side split of compound query terms into an `And` of parts, with relevance cases added to the judgement list. Backend only. Source: "Found, not fixed" of PR 380 (accepted limitation). | specified |
| EP-97 | accept-readiness-enum-additions-in-contract-ledger | contract | EP-67 | The OpenAPI contract has 7 readiness enum additions not covered by the compatibility ledger, so the release PR to main will fail the oasdiff step; add the `# @accepted` block with reasons and resolve the R6 `info.version` question. Source: "Found, not fixed" of PR 362. | specified |
| EP-98 | fix-remaining-doc-path-drift | docs | EP-30 | Living documents that still name files that no longer exist (`docs/RUNBOOK.md`, `scripts/pilot-data/README.md`) corrected or marked as history, and added to the reference check of EP-30. Source: "Found, not fixed" of PR 337. | specified |
| EP-99 | fix-pdf-export-long-product-ids | catalog | | PdfExportService draws the product id in a 40 pt column; ids with 8+ digits (Integer allows 10) overflow into the name and the PDF re-import loses the item. Source: PR #398 "Found, not fixed" (EP-68 property test, shrunk counterexample id=10000000, seed 80907520791222022); the export round-trip property is limited to 7 digits until fixed. | specified |
| EP-100 | split-admin-ui-bundle-by-route | admin-ui | | Lazy-loaded routes so the entry chunk shrinks; the bundle gate (admin-ui/scripts/check-bundle-budget.mjs) measures totalJS too, so splitting alone cannot pass it: the change proposes the new gate definition as a team decision without lowering entry-chunk protection. Source: course check 2026-12-06, CLOUD-ROUTINE 3d, seven blocked changes. | specified |
| EP-101 | evaluate-continuous-truth-in-positioning-lab | beaconlab | EP-11 | The lab reads simulated recordings (origin: simulated) but computes no error metrics because truth of kind continuous is not accepted as reference. Source: course check 2026-12-06 section 3; check against merged EP-11 first. | specified |
| EP-102 | add-swift-spatial-conformance-runner | swift | EP-02 | The spatial conformance vectors run in Python, TypeScript and Java; no Swift runner exists, so Swift spatial code (EP-04/EP-06 adopters) is not checked against the shared vectors. Source: course check 2026-12-06 section 3; check against EP-04 and EP-06 first. | specified |
| EP-103 | stabilize-beacon-lab-tests-under-load | beaconlab | | 3 timeouts in the beacon-lab suite (714 tests) under parallel load, green alone (42/42). Source: course check 2026-12-06 section 3. | specified |
| EP-104 | fix-layout-decoding-number-overflow | swift | EP-01 | `LayoutData` decoding traps (process abort) on JSON numbers outside the Int range: `Int(Double)` in `decodeFlexibleIntIfPresent` (`beaconMajor: 1e30`) and `Int64(Double)` in `decodeFlexibleString` (`layoutId: 1e30`); decode must throw a `DecodingError` instead. A layout from the server or a stored offline package can crash the app. Source: "Found, not fixed" of PR 436 (EP-69 fuzz tests, reproduced on Linux Swift 6.2). | specified |
| EP-105 | fix-recording-marker-combining-scalars | swift | EP-03 | `RecordingMetadata.isValidMarker` / `isValidSyncLabel` accept an ASCII digit followed by a combining scalar (e.g. `M5` + U+0301) although the recording format allows only ASCII labels; align with the Python and Lab validators and the shared conformance samples. Source: "Found, not fixed" of PR 436 (EP-69 property P4, `known` entry in property-regressions.json). | specified |
| EP-106 | ignore-layout-elements-without-coordinates | swift | EP-02, soft EP-104 | `LayoutElement.init(from:)` (`IndooroModels/LayoutData.swift`) decodes `x`/`y` with a required `decode`, so one element without coordinates makes the whole layout fail to load in the app, while `spatial-store-model` says such an element SHALL be ignored and block nothing (vector `invalid-size-ignored-and-missing-size`, flagged `layoutDoesNotDecode` in the Swift runner). Decode per element, drop invalid ones, keep the rest; remove the flag. Source: "Found, not fixed" of PR 447 (EP-102 review). | specified |
| EP-107 | record-replay-binary-provenance | simlab | | Prebuilt `indooro-replay` binaries carry no tree/commit provenance and the static build is not byte-reproducible, so a stale binary used by sim-lab shows only as a regression-gate failure (EP-62 writer used EP-06's binary; #430 shas differ per build environment). Source: orchestrator run 2026-12-06 afternoon. | specified |
| EP-108 | bound-pdf-parsing-time-and-memory | catalog | EP-22 | Belegplan PDF parsing has no timeout and no stream-cache cap, so a hostile or huge PDF can hold a worker thread and memory. Source: EP-22 review (PR 366) "not fixed"; bullet idea of 2026-12-06 afternoon. (EP-107 is taken by record-replay-binary-provenance, plan PR 450.) | specified |
| EP-109 | ignore-non-positive-element-sizes-in-ios-graph | swift | EP-02, EP-106 (hard, corrected by planner: the vector has an element without x) | iOS blocks grid cells for shelves with width 0 or negative height, while the spatial-store-model rule says elements with non-positive size are ignored and block nothing (vector invalid-size-ignored-and-missing-size stays a listed Swift divergence after EP-106). Source: EP-106 planner and review (PR 452), IndoorGraph.swift is shared with EP-06. | specified |
| EP-110 | complete-compound-word-list-for-common-products | backend-shopper | EP-42, EP-96 | The committed compound word list lacks common parts (e.g. mineral, wasser), so compound products are found only through name.parts and the EP-42 compound GIVEN does not hold in production. Source: PR 465 "Found, not fixed". | specified |
| EP-111 | split-editor-shared-contracts-chunk | admin-ui | EP-100 | The shared `contracts` chunk of the editor routes is at 149342 of the 150000-byte D-14 note threshold after EP-24 and EP-53 had to move code behind dynamic imports; the next editor feature (EP-54 in progress) trips it again. Source: EP-24/EP-53 PR notes, orchestrator queue idea 2026-12-06. Verified: the chunk is the whole editor core (named after the 1 KB leaf `contracts.ts`), chunkJS limit exists in the gate code but not in `bundle-budget.json`; plan in `openspec/changes/split-editor-shared-contracts-chunk/`. | specified |
| EP-112 | lazy-load-store-only-editor-panels | editor | EP-111, soft EP-54 | `LegacyEditorRoute` and `EditorRoute` both load the whole editor core although `mode === "store"` panels (floorplan import, underlay, repeat line, plan import, plan review, route preview) are unused in legacy mode; load them with `React.lazy` as one group after EP-111 split the chunk (about 70 KB less for the legacy route, prediction). Needs edits in `LayoutEditor.tsx`, so after EP-54, EP-20, EP-23 leave the editor lane; Suspense timing and visual baselines are the shared gates. Source: EP-111 design D3. | specified (PR #483) |
| EP-113 | bound-code-built-element-geometry-in-ios-graph | swift | EP-104, EP-109 | Finite but huge element geometry built in code (e.g. `x = 1e300`) still traps in `Int(floor(x))` in `IndoorGraph`; decoded layouts are bounded by EP-104, code-built ones are not. Source: EP-109 review (PR #462). (EP-112 is reserved by plan PR #473.) | specified |
| EP-114 | audit-beacon-moves-between-stores | backend-platform | EP-48 | A beacon moved from store A to store B logs only the ASSIGN entry for B; store A's audit log loses the removal. Log an UNASSIGN entry for the old store in the same transaction. Source: EP-48 rework report "not fixed" (orchestrator run 2026-12-06 afternoon). | specified (PR #490) |
| EP-115 | extract-search-quality-availability-decision | ci | EP-42 | `SearchQualityTest` decides skip-locally / fail-in-CI inline (`Assumptions.assumeTrue` vs `fail(...)`, lines 132-163 on eng/integration 2026-12-06), so neither branch has a test; extract a pure `decide(reachable, ci)` like `PostgresAvailabilityCondition.decide` and reuse it in the five OpenSearch integration tests with their own `requireOpenSearch()`. Source: PR #465, matrix row EP-42 "OpenSearch is not reachable". | specified |
| EP-116 | stabilize-ios-accessibility-xxl-ui-test | swift | | `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` failed on macOS CI twice on 2026-12-06 with different messages (#387 after 133 s, #445 after 196 s), green on re-run both times. Find the timing root cause (launch at XXL text size, waits); fix proof is `(Lokal: macOS/Xcode)`. Source: orchestrator run 2026-12-06. | idea |
| EP-117 | make-by-ids-endpoint-init-non-trapping | swift | EP-79 | `ProductsByIdsRequest.init` traps with `precondition` for more than 100 distinct ids (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift:112`), so the case cannot be unit-tested and a caller bug crashes the app; return a typed error or batch inside the type. Source: PR #468 "Found, not fixed". | claimed (planning, session_01HmikhQp34HgMBrRjfmAz4v) |
| EP-118 | extend-pdf-decoded-size-guard-to-patterns-and-type3 | catalog | EP-108 | `PdfDecodedSizeGuard` follows only form XObjects (`backend/indooro_server/src/main/java/at/htl/service/PdfDecodedSizeGuard.java:79` skips every other `PDXObject`); tiling patterns, Type 3 glyph procedures, fonts and images are not counted, so a decompression bomb there is not bounded. Add them with depth and total caps and bomb tests. Source: PR #477 residual risk. Narrowed: patterns and images are not reachable (probe 2026-12-07); covers Type 3 glyph procedures and font programs. | specified |
| EP-119 | consolidate-backend-test-service-reachability-probes | ci | EP-115 | 14 test classes under `backend/indooro_server/src/test/java` each define their own `private static boolean isReachable` (`grep -rn "boolean isReachable" backend/indooro_server/src/test`, 2026-12-07), e.g. `SearchQualityTest.java:309`, `ProductReindexIntegrationTest.java:207`; move them to one helper that uses the pure `decide(reachable, ci)` of EP-115. Source: PR #486 "out of scope". | claimed (planning, session_01HmikhQp34HgMBrRjfmAz4v) |
| EP-120 | fix-no-truth-warning-for-continuous-only-recordings | field | EP-101 | `scripts/field/validate_recording.py:235` warns `no-truth` ("keine Wahrheitsmarke (truth ausser kind continuous)") for a simulated recording that has only continuous truth, although the Lab and the benchmark accept it; give simulated and external origins an info line with the track point count instead of the warning, measured recordings keep the warning. Source: EP-101 proposal "Not touched ... only noted under Open Questions". | specified |

## When the queue runs low

Fewer than 10 rows with `state: idea`: a planner adds new ideas at the bottom (next free EP number). Sources: gaps
named in `../audit/*.md`, "Found, not fixed" sections of merged `eng/*` PRs, open questions in design documents,
`../research/**`, missing tests named by reviews. Each new row needs a one-line reason that points to its source.
Not allowed: Android app, paid services, hardware purchases, anything that needs team measurements to exist.

## Ideas from the course check of 2026-12-06 (take these before feature ideas; give each the next free EP number)

- `split-admin-ui-bundle-by-route`: lazy-loaded routes and editor so that the bundle gate passes without
  raising the budget. First in the `admin-ui` lane (`../CLOUD-ROUTINE.md` 3d). Source: seven blocked changes.
- `evaluate-continuous-truth-in-positioning-lab`: the lab reads simulated recordings (`origin: simulated`) but
  computes no error metrics because truth of `kind: continuous` is not accepted as reference. Source: course
  check, section 3. Check against EP-11 first.
- `add-swift-spatial-conformance-runner`: the spatial vectors run in Python, TypeScript and Java; no Swift
  runner exists. Source: course check, section 3. Check against EP-04 and EP-06 first.
- `stabilize-beacon-lab-tests-under-load`: 3 timeouts in the beacon-lab suite when run in parallel, green alone.
  Source: course check, section 3.
- Planner rule added: "Impact" names every shared gate the change can hit (admin-ui bundle budget, contract
  ledger, Flyway order, visual baselines) and how the change stays inside it.

## Ideas from the orchestrator run of 2026-12-06 afternoon (findings, not features)

- `refresh-shopping-list-items-after-relocation` (swift, needs EP-44 merged; tags `(Lokal: macOS/Xcode)`): app refresh of list items by `by-ids`, skip of `UNAVAILABLE` items in the tour (`ShoppingListItemStatus.skipped`), text "verlegt". Source: EP-44 task 8.3. Check overlap with EP-79 `add-shopper-list-refresh-by-ids` first. **Covered by EP-79** (its proposal names exactly this split-off; checked 2026-12-06 21:55Z).
- `audit-beacon-moves-between-stores` (EP-114; backend-platform, after EP-48): a beacon moved from store A to B logs only the ASSIGN entry for B. Source: EP-48 rework report "not fixed".
- `bound-pdf-parsing-time-and-memory` (catalog): no timeout or stream-cache cap in Belegplan PDF parsing. Source: EP-22 review "not fixed".
- `record-replay-binary-provenance` (simlab): prebuilt `indooro-replay` binaries carry no tree/commit provenance and the static build is not byte-reproducible, so a stale binary shows only as a regression-gate failure. Source: EP-62 and #430 findings.
- `split-editor-shared-contracts-chunk` (admin-ui): the shared `contracts` chunk of the editor routes is at 149342 of the 150000 D-14 note threshold after EP-24 and EP-53 each had to move code behind dynamic imports; the next editor feature trips it again. Measure what the chunk holds (vite manifest) and split it structurally. Source: EP-53 review 2026-12-06.
- `stabilize-ios-accessibility-xxl-ui-test` (EP-116; swift, Lokal for the fix proof): `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` failed on macOS CI twice on 2026-12-06 with different messages ("Tour starten" missing after 133 s on #387; "Filialkarte UITEST-001 erscheint nicht" after 196 s on #445), green on re-run both times. Find the timing root cause (simulator launch at XXL text size, waits). Source: orchestrator run 2026-12-06.
- `complete-compound-word-list-for-common-products` (backend-shopper): the committed `compound_words_de.txt` lacks common parts such as `mineral` and `wasser`, so "wasser" finds "Mineralwasser" only through `name.parts` and the EP-42 GIVEN ("compound split into parts") does not hold for the production index. Source: PR #465 "Found, not fixed".
- `extract-search-quality-availability-decision` (EP-115; ci): `SearchQualityTest.requireOpenSearch` / `isCi()` read the environment directly, so the skip-locally / fail-in-CI branches have no test; extract a pure `decide(reachable, ci)` like `PostgresAvailabilityCondition.decide`. Source: PR #465, matrix row EP-42 "OpenSearch is not reachable".
- `bound-code-built-element-geometry-in-ios-graph` (swift): finite but huge values (e.g. `x = 1e300`) in elements built in code still trap in `Int(floor(x))` in IndoorGraph; decoded layouts are bounded by EP-104. Source: EP-109 review (PR #462).
