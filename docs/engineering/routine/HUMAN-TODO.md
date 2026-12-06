# Open tasks for humans

Maintained by the routine. Open tasks (`- [ ]`) tagged `(Lokal: …)`, `(Gerät: …)`, `(Geraet: …)` or `(Mensch: …)` in `openspec/changes/<id>/tasks.md` of every change whose status in `docs/engineering/backlog.yaml` is `merged` or `merged-open-human-tasks`. `file:line` points at the source line; the file is regenerated from those sources.

## Summary by kind

| Kind | Open tasks | Changes |
|---|---|---|
| macOS/Xcode runs | 22 | port-navigation-core-to-linux, extend-recording-format-provenance, add-layout-reachability-validation, optimize-shopping-route-order |
| Device/beacon runs | 1 | extend-recording-format-provenance |
| Docker/local runs | 10 | add-layout-reachability-validation, add-catalog-import-sessions, add-admin-ui-e2e-suite, add-local-dev-stack, add-contract-compatibility-check |
| Team decisions / other human tasks | 16 | extend-recording-format-provenance, add-floorplan-vector-import, add-catalog-import-sessions, add-catalog-stable-product-key, extend-ci-test-coverage, add-admin-ui-e2e-suite, add-positioning-lab-headless-cli, optimize-shopping-route-order, add-privacy-and-retention-controls, compare-positioning-technologies-study, add-local-dev-stack, add-contract-compatibility-check |
| **Total** | **49** | |

## Team decisions (open, concerning merged changes)

- **TD-4** (concerns EP-01, EP-03): PR #226 (field-day debug build) is open and conflicting. Whoever merges #226 resolves the conflicts in `NavigationReplay.swift` and the recorder.
- **TD-7** (concerns EP-15, merged with V21; EP-14, EP-16, EP-18 pending): Flyway numbering. The merging person assigns the next free number at merge time.
- **TD-9** (concerns EP-02 and EP-12, both merged): confirm the spatial model decisions (anchor/poi/checkout/cooler blocking, meaning of `accessAngle`; the editor writes 90 everywhere).
- **TD-15** (concerns EP-47, merged-open-human-tasks): legal wording, privacy notice, retention justification and data-subject procedure for `docs/privacy/DATA_INVENTORY.md`; periods of the two opt-in steps.

- **Bundle budget (blocks 6 reviewed changes: EP-19 #369, EP-22 #366, EP-23 #370, EP-48 #371, EP-52 #381, EP-55 #376; EP-44 #379 also needs ~2.7 kB for its dialog; EP-66 #385 is reviewed and needs ~6.3 kB raw to mount its import panel, tasks 5.2/5.3)**: admin-ui `check:bundle` budget totalJS 635000 B raw / 202000 B gzip, css 94019 B; eng/integration is at 634045 / 201380. Each PR alone (totalJS raw/gzip): EP-19 639384/203023, EP-22 638979/202473, EP-23 647856/205843 (+css 94258), EP-48 643482/203857 (+css 94407), EP-52 635135/201726, EP-55 635609/201917. All six are independently reviewed and mergeable apart from the budget. Decide: raise totalJS (all together roughly +35 kB raw / +9 kB gzip, css +0.7 kB) or cut features. The routine does not change the gate by itself.
- **EP-41 offline store package (7.4)**: new mobile GET routes check only that a store is ACTIVE (like the layout route); beacons and catalogue of an ACTIVE but not yet released store are readable by UUID. The new GET routes are not rate-limited (out of scope in the proposal). Decide whether to require release state and/or add limits.
- **EP-25 rounding rule (design open question 4)**: the channel spec makes round-half-to-even normative; sim-lab rounds half up (two declared tie vectors fail there) and the lab now rounds half to even on exact ties. Decide: half-up normative (spec edit) or sim-lab to half-to-even (changes its golden digest).
- **Layout save concurrency**: EP-20 delivered history and restore only; optimistic concurrency (version check, 409 on conflicting save) is assigned to EP-16 (blocked-team, TD-2). Until then concurrent editor saves overwrite each other.
- (previous entry) **Bundle budget (EP-19, blocked, PR #369)**: admin-ui `check:bundle` totalJS raw 636494 B > budget 635000 B (gzip within budget). Decide: raise `totalJS.raw` in `admin-ui/scripts/bundle-budget.json` by about 5 kB (already raised once for EP-13), or require a size cut. The routine does not change the gate by itself.
- **EP-13 task 0.5 (Mensch)**: PDF stage decision; tasks 7.1-7.4 of add-floorplan-vector-import wait for it.

## For the release PR to main (copy as is)

- EP-67: the release PR to main needs a new `# @accepted` block in api/openapi/oasdiff-accepted-breaking.txt for 7 readiness enum values; and `info.version` of the shared contract must be raised (rule R6 warning).
- EP-03: decide the order of task 7.1 (recorder writes /3 measured) vs. the next field day; until then /2 field recordings count as `unknown`.
- EP-56 / admin-ui: `page-states.spec.ts` flakes under load (pre-existing).
- Backend tests hard-code ports 8081 and OpenSearch 9201 (parallel runs collide); `backend/indooro_server/mvnw` is not executable in git (mode 100644).

## Per change (backlog order)

### port-navigation-core-to-linux (EP-01, merged into eng/integration, PR #286)

Role: person with a Mac and Xcode. macOS CI job `swift-tests` on PR #286 was green, which covers part of this.

- (Lokal: macOS/Xcode) 0.2 Record the starting state from the audit or by running it: macOS (command below) expects 402 tests, 2 skipped, 0 failures; root (command below) … — `openspec/changes/port-navigation-core-to-linux/tasks.md:4`
  - Command: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test`
  - Command: `cd swift/indooro-EinkaeuferFinal && swift test`
  - Command: `swift test --filter NavigationReplayTests | grep "^REPLAY "`
- (Lokal: macOS/Xcode) 4.1 Edit `Packages/IndooroKit/Package.swift` as in design D3: `coreOnly` flag (`#if os(Linux)` or `Context.environment["INDOORO_CORE_ONLY"] == "1"`), two … — `openspec/changes/port-navigation-core-to-linux/tasks.md:30`
  - Command: `INDOORO_CORE_ONLY=1 swift package describe --type json | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(t['name'] for t in d['targets']))"`
- (Lokal: macOS/Xcode) 4.1b the (command below) check on macOS. — `openspec/changes/port-navigation-core-to-linux/tasks.md:32`
  - Command: `INDOORO_CORE_ONLY=1 swift package describe`
- (Lokal: macOS/Xcode) 5.2 Delete `Tests/IndooroNavigationCoreTests/{SeededRandom,SyntheticWalk,SyntheticRecording,TestLayouts}.swift` and … — `openspec/changes/port-navigation-core-to-linux/tasks.md:40`
  - Command: `swift test`
- (Lokal: macOS/Xcode) 5.3 Delete `Positioning/Engine/` (12 files). In root `Package.swift` remove `"Positioning/Engine"` from `sources`, add `.product(name … — `openspec/changes/port-navigation-core-to-linux/tasks.md:41`
  - Command: `swift test`
- (Lokal: macOS/Xcode) 6.2 Record the largest observed Linux vs macOS deviation per class (position, confidence, relative metric) using a one-off (command below) comparison … — `openspec/changes/port-navigation-core-to-linux/tasks.md:48`
  - Command: `swift test --filter NavigationReplayTests`
- (Lokal: macOS/Xcode) 9.2 (command below), (command below), and (command below); compare `REPLAY` lines with the baseline from 4.2. — `openspec/changes/port-navigation-core-to-linux/tasks.md:66`
  - Command: `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test && INDOORO_CORE_ONLY=1 swift test)`
  - Command: `(cd swift/indooro-EinkaeuferFinal && swift test)`
  - Command: `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`
- (Lokal: macOS/Xcode) 9.2a Scenario "Apple build does not compile the shim": confirm in the macOS build log that `SIMDShim.swift` contributes no symbols (`#if … — `openspec/changes/port-navigation-core-to-linux/tasks.md:67`

- (Mensch: Team) Decide whether `Swift core (Linux)` becomes a required check once the workflow reaches `main`. (Manual item from the previous file, not a tagged task.)

### define-spatial-store-model (EP-02, merged into eng/integration, PR #287)


- Archive order: run `openspec archive define-spatial-store-model` only after the team confirmed the decisions above.

### extend-recording-format-provenance (EP-03, merged into eng/integration)

- (Lokal: macOS/Xcode) 0.4 Record the baselines for the regression guard: (command below) (expected from audit: 402 tests, 2 skipped; plus any tests already in the base) … — `openspec/changes/extend-recording-format-provenance/tasks.md:6`
  - Command: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5`
  - Command: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py' 2>&1 | tail -3`
  - Command: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm test 2>&1 | tail -6`
- (Lokal: macOS/Xcode) 1.2 Capture replay baselines of all existing recordings: for every `*.jsonl` in `swift/indooro-EinkaeuferFinal/NavigationFixtures/` and … — `openspec/changes/extend-recording-format-provenance/tasks.md:12`
  - Command: `npm test -- src/data/samples.test.ts`
- (Lokal: macOS/Xcode) 3.6b Run (command below); the Apple-only root package cannot be built on Linux, so the Swift comparison edits of 3.6 (including the `kind: continuous` … — `openspec/changes/extend-recording-format-provenance/tasks.md:34`
  - Command: `(cd swift/indooro-EinkaeuferFinal && swift test --filter IndooroPositioningCompareTests)`
- (Lokal: macOS/Xcode) 4.3b Compile check of the root package and the app: (command below) and (command below) from 7.1 (not buildable on Linux: `IndooroPositioning` is … — `openspec/changes/extend-recording-format-provenance/tasks.md:41`
  - Command: `(cd swift/indooro-EinkaeuferFinal && swift build --build-tests)`
  - Command: `xcodebuild build`
- (Lokal: macOS/Xcode) 4.5 Run the full `IndooroKit` suite and the root package suite : counts equal to 0.4 plus the new tests, 0 failures; compare replay lines with 1.2. — `openspec/changes/extend-recording-format-provenance/tasks.md:43`
- (Lokal: macOS/Xcode) 7.1 Switch `RecordingMetadata.schema` to `"indooro-recording/3"` and make `RecordingMetadata.sessionRecord` set `origin = .measured`, `receiver = nil` … — `openspec/changes/extend-recording-format-provenance/tasks.md:60`
  - Command: `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test)`
  - Command: `(cd swift/indooro-EinkaeuferFinal && swift test)`
  - Command: `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator'`
- (Gerät: iPhone + Beacons) 7.2 Run a DEBUG build on an iPhone, record 2 minutes with scenario S1, role evaluation, one marker and one sync mark, export the file, then run (command … — `openspec/changes/extend-recording-format-provenance/tasks.md:61`
  - Command: `python3 -I scripts/field/check_recording_anonymized.py <file>`
  - Command: `scripts/field/analyze_walk.sh`
- (Mensch: Team) 7.3 Confirm the merge date of 7.1 is not within a field day and that the laptops used for evaluation have this change merged (design D7). — `openspec/changes/extend-recording-format-provenance/tasks.md:62`
- (Lokal: macOS/Xcode) 9.2 Run the two (command below) commands and (command below) from 7.1, and `diff -u` the replay lines captured with 1.2 against the baseline. — `openspec/changes/extend-recording-format-provenance/tasks.md:73`
  - Command: `swift test`
  - Command: `xcodebuild build`

### add-layout-reachability-validation (EP-12, merged into eng/integration, PR #289)

- (Lokal: macOS/Xcode) 0.1b Swift derivation passes the vectors (Swift adoption of the spatial model is owned by EP-04/EP-06, see backlog lane notes). — `openspec/changes/add-layout-reachability-validation/tasks.md:5`
- (Lokal: macOS/Xcode) 0.6 Record the iOS entrance-to-shelf results on the shared vectors and require the new validator to agree. Report any mismatch before enabling … — `openspec/changes/add-layout-reachability-validation/tasks.md:10`
- (Lokal: Docker) 4.3 Run (command below) locally (needs Docker; ) or the equivalent test slice; the synthetic market must stay GREEN or the PR must explain the new … — `openspec/changes/add-layout-reachability-validation/tasks.md:39`
  - Command: `scripts/ops/full_run/run_full_local.sh`
- (Lokal: macOS/Xcode) 6.1 Locate the target/stop card view with `grep -rn "Regal" swift/indooro-EinkaeuferFinal/indooroApp/Views` and the code path that clears the route … — `openspec/changes/add-layout-reachability-validation/tasks.md:53`
- (Lokal: macOS/Xcode) 6.2 Remove the `#if DEBUG` guard around `unreachableShelves` in `BeaconManager.rebuildNavigationPipeline`; store the unreachable ids in the session … — `openspec/changes/add-layout-reachability-validation/tasks.md:54`
- (Lokal: macOS/Xcode) 6.3 Show "Kein Weg zu diesem Regal" and clear the route for such targets; add a unit test in `UnreachableShelfTests.swift` style and a SwiftUI preview or … — `openspec/changes/add-layout-reachability-validation/tasks.md:55`
- (Lokal: macOS/Xcode) 6.4 (command below) in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests; confirm no new strict-concurrency warnings. — `openspec/changes/add-layout-reachability-validation/tasks.md:56`
  - Command: `swift test`

- Note: pre-existing Playwright timing flake `admin-ui/tests/browser/page-states.spec.ts:29` (passes alone).

### add-floorplan-vector-import (EP-13, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.5 Ask the team whether the optional PDF stage (section 7) and the dependency `pdfjs-dist` are wanted; record the answer in `design.md` Open Questions. … — `openspec/changes/add-floorplan-vector-import/tasks.md:7`
- (Mensch: Team besorgt einen echten Plan als SVG, oder als Vektor-PDF wenn Abschnitt 7 umgesetzt ist) 8.1 Import it locally, record the number of proposals per kind, the accepted share and the time to a usable draft in the PR description; do not … — `openspec/changes/add-floorplan-vector-import/tasks.md:61`

### add-catalog-import-sessions (EP-15, merged into eng/integration, PR #288)

- (Mensch: Team-Entscheid) 0.4 Ask the team: default of `indooro.catalog.layout-code-validation` (`enforce` proposed) and whether real retailer article numbers fit an integer id … — `openspec/changes/add-catalog-import-sessions/tasks.md:6`
- (Lokal: Docker) 6.4 Extend (command below) payload with a re-import step and run it once; note the result in the PR. — `openspec/changes/add-catalog-import-sessions/tasks.md:49`
  - Command: `scripts/ops/full_run/run_full_local.sh`
- (Mensch) 8.4 First import of a real retailer file through the session path when the data exists; record rejected-row reasons and the time needed in the PR. — `openspec/changes/add-catalog-import-sessions/tasks.md:62`

- Note: legacy `POST /api/products/bulk` and product indexing now return 409 `STORE_LOCKED` while an import session applies (writer lock, in-process only).
- (Mensch, TD-7) Flyway: this change uses `V21__catalog_import_sessions.sql`; re-check numbering when bringing `eng/integration` to `main`. CI `backend` job now has a Postgres 16 service. (Manual note from the previous file.)

### add-catalog-stable-product-key (EP-21, merged into eng/integration)

- (Mensch: Team-Entscheid) 8.2 Answer the open questions in `design.md` (retailer key type, check-digit strictness) before the first real retailer file is imported. — `openspec/changes/add-catalog-stable-product-key/tasks.md:54`

### extend-ci-test-coverage (EP-28, merged into eng/integration)

- (Mensch: open the PR on GitHub and confirm that the jobs `python-scripts`, `legacy-admin-node`, `test-inventory` and the new artifacts appear and are green; decide about required checks, open question 3.) 5.5  — `openspec/changes/extend-ci-test-coverage/tasks.md:45`

### add-admin-ui-e2e-suite (EP-56, merged into eng/integration)

- (Lokal: Docker oder PostgreSQL 16) 0.3 Start PostgreSQL 16 and OpenSearch 2.9 locally ((command below), OpenSearch as in `docker-compose.yml` service `opensearch`). Without Docker only … — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:5`
  - Command: `docker run --rm -p 127.0.0.1:5433:5432 -e POSTGRES_DB=indooro -e POSTGRES_USER=indooro -e POSTGRES_PASSWORD=e2e-only postgres:16`
- (Lokal: Docker oder PostgreSQL 16) 0.4 Spike: build the bundle and jar ((command below), (command below)), start the jar with the environment of design decision 3 and a manual mock … — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:6`
  - Command: `cd admin-ui && npm run package:candidate`
  - Command: `cd backend/indooro_server && mvn -B package -DskipTests`
  - Command: `curl -H "Authorization: Bearer <token>" http://127.0.0.1:8089/api/admin/me`
- (Lokal: Docker oder PostgreSQL 16) 3.1 `tests/e2e/store-setup.spec.ts`: admin creates a store through `/admin/next/stores/new/` (locators as `tests/browser/store-create.spec.ts`), asserts … — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:24`
  - Command: `cd admin-ui && npx playwright test -c playwright.e2e.config.ts --project=e2e store-setup`
- (Lokal: Docker oder PostgreSQL 16) 3.4 `tests/e2e/catalog-import.spec.ts` (project `e2e-catalog`): store by API, `/admin/next/products/`, select the store, upload a generated CSV with 3 … — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:27`
  - Command: `npx playwright test -c playwright.e2e.config.ts --project=e2e-catalog`
- (Lokal: Docker oder PostgreSQL 16) 3.5 Run all four twice on the same database with different `E2E_RUN_ID` (scenario "Two runs on one database"); fix any assumption on empty tables. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:28`
- (Mensch: Team) 5.2 Push the branch and confirm the first workflow run is green in GitHub Actions; record the run time in the PR text and decide open questions 1 and 2 … — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:39`
- (Lokal: Docker oder PostgreSQL 16) 6.3 (command below) green with PostgreSQL and OpenSearch running; then (command below) exits non-zero before the backend starts. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:45`
  - Command: `cd admin-ui && npm run test:e2e`
  - Command: `E2E_DB_HOST=db.example.org npm run test:e2e`

### add-positioning-lab-headless-cli (EP-29, merged into eng/integration)

- (Mensch: first real campaign evaluation with the CLI is not part of this change.) 4.5 Open the PR against `eng/integration`; tick tasks only for what was run. — `openspec/changes/add-positioning-lab-headless-cli/tasks.md:42`

### optimize-shopping-route-order (EP-38, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.3 Optional: compare the vector cases without checkout with `TourPlanner` on the same grid (tie-break by title differs; use equal titles); report … — `openspec/changes/optimize-shopping-route-order/tasks.md:41`
- (Mensch: Team-Entscheid) 5.4 Answer the open questions 1, 2, 4 and 5 of design.md; record the decision in the PR. — `openspec/changes/optimize-shopping-route-order/tasks.md:42`

### add-privacy-and-retention-controls (EP-47, merged into eng/integration)

- (Mensch: Team) 5.4 Review the rows for device, field, lab and backup stores (not machine-checked) and fill the legal columns after TD-15. — `openspec/changes/add-privacy-and-retention-controls/tasks.md:43`
- (Mensch: Team) 6.4 Decide TD-15 (legal wording, periods of the opt-in steps) before any opt-in step is enabled in a real environment; the code ships with both off. — `openspec/changes/add-privacy-and-retention-controls/tasks.md:50`

### compare-positioning-technologies-study (EP-63, merged into eng/integration)

- (Mensch: literature access) 6.1 Close `source needed` cells: read the primary sources, add them first to a literature note under `docs/engineering/research/` with their evidence … — `openspec/changes/compare-positioning-technologies-study/tasks.md:43`
- (Mensch: team) 6.2 Decide the open questions of `design.md` (CI wiring, whether AD-2 "Rejected for now" is revisited, owner of the gaps, German summary). — `openspec/changes/compare-positioning-technologies-study/tasks.md:44`

### add-local-dev-stack (EP-71, merged into eng/integration)

- (Lokal: Docker) 5.1 On a machine with Docker, JDK 21 and Python 3: (command below), (command below) in a second terminal, (command below) twice, (command below), log in … — `openspec/changes/add-local-dev-stack/tasks.md:35`
  - Command: `scripts/dev/stack.sh up`
  - Command: `scripts/dev/stack.sh backend`
  - Command: `scripts/dev/stack.sh seed`
  - Command: `scripts/dev/stack.sh status`
  - Command: `scripts/dev/stack.sh down`
  - Command: `scripts/dev/stack.sh reset --yes`
- (Mensch: Team) 5.2 Decide the open questions 1 to 4 of the design. — `openspec/changes/add-local-dev-stack/tasks.md:36`

### add-contract-compatibility-check (EP-67, merged into eng/integration)

- (Lokal: Docker) 4.3 On a machine with a Docker daemon: (command below) exits `0` or `2` (not `3`), and with a ledger entry removed from the working tree the … — `openspec/changes/add-contract-compatibility-check/tasks.md:31`
  - Command: `npm run contract:breaking -- --base-ref origin/main`
- (Mensch: first GitHub run) 4.4 Open the pull request and confirm the job `contract` step "Breaking-change check against the target branch" runs (command below), pulls the pinned … — `openspec/changes/add-contract-compatibility-check/tasks.md:32`
  - Command: `npm run contract:breaking`

## Merged changes without open tagged tasks

fix-engineering-doc-drift (EP-30)
