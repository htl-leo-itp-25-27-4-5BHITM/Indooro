# Labs, simulation, field and ops tooling — agent guide

Verified against commit 57ba5533 (2026-12-12). If code moved, fix this page in the same PR.

## 1 What it is

**Normal product work (backend, admin, iOS features) never needs:** `tools/beacon-lab`, `tools/sim-lab`, `channel/`, `scripts/field`, `scripts/pilot-eval`, `scripts/pilot-data`, `scripts/search`, `scripts/ios`, `indooro-motion/`, `indooro-ad-v2/`, and the dead items in section 7. No product component imports the labs.

**You need this page when:**
- you change the recording format (`indooro-recording/2|3`) or what the iOS recorder writes;
- you change a walkable-grid, blocking-type, access-cell or aisle rule (backend readiness, editor reachability, Swift graph);
- you change Swift positioning code and the benchmark gate (`benchmark.yaml`) fails or must run;
- you change coverage/readiness beacon rules (`coverage-rule.json`);
- you prepare or evaluate a field day, plan beacon positions, evaluate the pilot, or run backup/restore/smoke scripts (`scripts/ops`);
- you touch a doc that quotes accuracy or latency numbers.

Everything in the lab chain is **synthetic or simulated**. No real beacon measurement exists in the repo (section 5). Lab numbers are never app numbers.

## 2 Layout

| Path | Role |
|---|---|
| `recording/` | `indooro-recording/2|3` schema, valid/invalid samples, conformance runner. The shared contract. |
| `spatial/` | Spatial store model: Python reference, 46 conformance vector cases, `DIVERGENCES.md` (stale). |
| `channel/` | BLE channel model for generators only: reference, profiles, vectors. |
| `tools/sim-lab/` | Python `simlab` simulator, benchmark harness and baseline, plan-eval, sensitivity, datasets, storegen. |
| `tools/beacon-lab/` | Browser "Positioning Lab" (React/Vite) plus headless CLI. |
| `scripts/field`, `scripts/beacon-planner`, `scripts/pilot-eval`, `scripts/pilot-data` | Pilot field and evaluation scripts (Python stdlib). |
| `scripts/ops`, `scripts/dev` | Operator scripts; local stack and mock mobile API. |
| `scripts/docs`, `scripts/ci`, `scripts/contract` | Repo guards (doc references, claims, test inventory, simulated outputs, OpenAPI contract). |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI`, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroDeviceOffsetsCLI` | Swift `indooro-replay` (real estimators, headless) and device RSSI offset fitting. |

## 3 Entry points

| Tool | Purpose | Runtime | Entry | Run | Test | CI workflow | Pilot / research |
|---|---|---|---|---|---|---|---|
| `recording/` | format contract | Python stdlib | `recording/conformance/run_conformance.py` | `python3 -I recording/conformance/run_conformance.py [--check] [--sample NAME]` | `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'` | `recording-format.yaml` | pilot |
| `spatial/` | spatial model reference | Python stdlib | `spatial/reference/run_vectors.py` | `python3 -I spatial/reference/run_vectors.py --check` | `python3 -I -m unittest discover -s spatial/reference -p 'test_*.py'` | `spatial-model.yaml` | pilot (editor reachability) |
| `channel/` | generator channel model | Python stdlib | `channel/reference/run_vectors.py` | `python3 -I channel/reference/run_vectors.py --check` | `python3 -I -m unittest discover -s channel/reference -p 'test_*.py'` | `channel-model.yaml` | research |
| `tools/sim-lab` | simulator, `simlab` CLI | Python >=3.11, numpy | `tools/sim-lab/indooro_sim/cli.py` | `simlab generate straight --seed 1 --out /tmp/x` | `pytest tools/sim-lab/tests -q` | `sim-lab.yaml` | research |
| `simlab benchmark` | real Swift estimators on simulated recordings, baseline gate | Python + Swift binary | `tools/sim-lab/indooro_sim/bench/` | `simlab benchmark run --suite smoke --out out/smoke && simlab benchmark check --result out/smoke/result.json` | `pytest tools/sim-lab/tests/bench tools/sim-lab/tests/htmlreport` | `benchmark.yaml` | gate for Swift positioning changes, simulated |
| `simlab plan-eval`, `plan-optimize` | compare or propose beacon plans | Python, optional Swift binary (`--no-replay` skips it) | `tools/sim-lab/indooro_sim/plan_eval/`, `tools/sim-lab/indooro_sim/optimize/` | `simlab plan-eval --layout L.json --plan plan.csv --no-replay --out out/c` | `tools/sim-lab/tests/plan_eval`, `tools/sim-lab/tests/optimize` | `plan-eval.yaml` | research |
| `simlab sensitivity`, `dataset`, `storegen` | sweeps, external datasets, synthetic stores | Python | `tools/sim-lab/indooro_sim/sensitivity`, `tools/sim-lab/indooro_sim/datasets`, `tools/sim-lab/indooro_sim/storegen` | see `tools/sim-lab/README.md` | `tools/sim-lab/tests/sensitivity`, `tools/sim-lab/tests/datasets`, `tools/sim-lab/tests/storegen` | `sim-lab.yaml`, `simulated-outputs.yaml` | research |
| `tools/beacon-lab` | browser analysis lab, CLI `evaluate` | TS, Node `^22.13 || ^24` | `tools/beacon-lab/src/main.tsx`, `tools/beacon-lab/src/cli/main.ts` | `cd tools/beacon-lab && npm ci && npm run dev` (port 4317) | `npm test`, `npm run typecheck`, `npm run test:e2e` | `beacon-lab.yaml` | research; field-day analysis |
| `indooro-replay` | headless replay of recordings through the real Swift pipeline | Swift | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI` | `swift build -c release --product indooro-replay` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` | `swift test --filter IndooroReplayTests` | `swift-linux.yaml`, `benchmark.yaml` | pilot |
| `scripts/field` | field day: anonymise, validate, import, compare, verdict, walk report | Python stdlib + sh | `scripts/field/README.md` | `scripts/field/analyze_walk.sh <file>.jsonl --layout L.json` | `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` | `field-tools.yaml` | pilot, zero real input yet |
| `scripts/beacon-planner` | propose beacon positions (CSV, SVG, layout patch) | Python stdlib | `scripts/beacon-planner/plan.py` | `python3 -I scripts/beacon-planner/plan.py <layout.json> --out plan-out` | `python3 -I -m unittest discover -s scripts/beacon-planner` | `extra-tests.yaml`, `plan-eval.yaml` | pilot |
| `scripts/pilot-eval` | pilot metrics vs `criteria.json` | Python stdlib | `scripts/pilot-eval/evaluate.py` | `python3 -I scripts/pilot-eval/evaluate.py --study DIR --out DIR` | `python3 -I -m unittest discover -s scripts/pilot-eval` | `extra-tests.yaml` | pilot; committed samples are invented ("SYNTH") |
| `scripts/pilot-data` | CSV product list to NDJSON, validated against layout | Python stdlib | `scripts/pilot-data/csv_to_ndjson.py` | see `scripts/pilot-data/README.md` | `scripts/pilot-data/test_csv_to_ndjson.py` | `extra-tests.yaml` | pilot |
| `scripts/ops` | backup, restore, export, catalog load, smoke | Python + kubectl/docker | `scripts/ops/README.md` | per script | `python3 -I -m unittest discover scripts/ops` | `ci.yaml` | pilot ops; spec `ops-script-tests` |
| `scripts/dev` | `stack.sh` local stack, `mock_mobile_api.py` (used by iOS UI tests), `seed_readiness_demo.py` | sh and Python | `scripts/dev/stack.sh` | see `docs/guides/LOCAL_STACK.md` | `scripts/dev/test_stack_files.py` (exempt in inventory, not run in CI) | `ios.yaml` uses the mock API | dev |
| `scripts/search` | `derive_compound_candidates.py`, report only, untested | Python | `scripts/search/derive_compound_candidates.py` | run directly | none (gate is Java `CompoundWordListTest`) | none | maintainer |
| `scripts/docs` | doc guards | Node | `scripts/docs/check-doc-references.mjs` | `node scripts/docs/check-doc-references.mjs` | `node --test "scripts/docs/*.test.mjs"` | `docs-check.yaml` | CI |
| `scripts/ci` | simulated-output gate, test inventory, port/failsafe checks, `stamp-replay-build.sh` | Python and sh | `scripts/ci/check_simulated_outputs.py` | `python3 scripts/ci/check_simulated_outputs.py --check-register` | `python3 -I -m unittest discover -s scripts/ci` | `simulated-outputs.yaml`, `extra-tests.yaml`, `benchmark.yaml` | CI |
| `scripts/contract` | OpenAPI compatibility, parity, resource access and type generation | Node | `scripts/contract/check-breaking.mjs`, `scripts/contract/check-access.mjs` | root `package.json` scripts `contract:*` | `scripts/contract/*.test.mjs` | `ci.yaml` | product CI, not a lab |
| `scripts/ios` | one-shot Ruby xcodeproj mutators (`add_*.rb`), `install-debug-on-device.sh`, `run-ui-tests.sh` | Ruby and sh | `scripts/ios/` | by hand | none | UNVERIFIED which workflow calls `run-ui-tests.sh` | LEGACY (the `add_*` scripts are historical) |

## 4 Shared contracts: what must change together

| Contract | Source of truth | Consumers that must change in the same PR | Parity check |
|---|---|---|---|
| Recording format | `recording/schema/indooro-recording-3.schema.json`, `recording/README.md` | Swift `NavigationRecordLine`/`NavigationReplay.swift` (IndooroNavigation); `tools/beacon-lab/src/data/import.ts`; `scripts/field/validate_recording.py`, `scripts/field/check_recording_anonymized.py`; `tools/sim-lab/indooro_sim/recording.py`; runner `recording/conformance/run_conformance.py` | samples `recording/schema/samples/valid`, `recording/schema/samples/invalid` + `expectations.json`; Swift `RecordingConformanceTests`; `tools/beacon-lab/src/data/recordingConformance.test.ts`; `scripts/field/test_recording_schema_agreement.py` |
| Spatial model (blocking types, walkable grid, components, access cells, aisles, footprints) | `spatial/reference/spatial_model.py`, `spatial/vectors/*.json` | Java `backend/indooro_server/src/main/java/at/htl/admin/readiness/SpatialModel.java`; `admin-ui/src/editor/reachability.ts`; Swift `IndoorGraph.swift`, `AccessCells.swift`, `SpatialAisles.swift`; `tools/beacon-lab/src/spatial/spatialModel.ts`; `tools/sim-lab/indooro_sim/spatial.py` | `SpatialModelVectorTest.java`, `LayoutReachabilityVectorTest.java`; `admin-ui/src/editor/spatialModel.test.ts`; Swift `SpatialGridVectorTests` (allow-list that fails on stale entries); `tools/beacon-lab/src/spatial/spatialModel.test.ts`; `tools/sim-lab/tests/test_spatial_vectors.py` |
| Second, older walkable rules (not under vectors) | none | `StoreReadinessEvaluator.blockedCells` (old rule), `admin-ui/src/editor/coverage.ts`, `tools/beacon-lab/src/planning/walkable.ts`, `scripts/beacon-planner/layout.py` (two rules), `tools/sim-lab/indooro_sim/layout.py`, customer web grid | `spatial/reference/compare_legacy.py` only; changing the shared rule does NOT update these |
| Channel model (distance to RSSI, generators) | `channel/reference/channel_model.py`, `channel/vectors/mean-model.json`, `statistics.json`, `crowd-shadow.json`, `channel/profiles/` | `tools/sim-lab/indooro_sim/signal.py`; `tools/beacon-lab/src/channel/model.ts`; `scripts/field/make_synthetic_*.py` | `tools/sim-lab/tests/test_channel_vectors.py`, `test_channel_profile_drift.py`; `tools/beacon-lab/src/channel/golden.test.ts`. Estimators never read it (AD-6) |
| Benchmark metrics (percentiles, jump rate, aisle correctness, recovery) | `tools/sim-lab/benchmark/vectors/metrics/*.json` (18 files) | `tools/sim-lab/indooro_sim/metrics.py`; `tools/beacon-lab/src/positioning/benchmarkMetrics.ts`, `aisleMetrics.ts` | both test suites run the vectors; Swift side UNVERIFIED. `recording/schema/truth-at-time-vectors.json` covers truth lookup |
| Coverage rule | `backend/indooro_server/src/main/resources/readiness/coverage-rule.json` | Java `CoverageRule.java`; admin-ui coverage overlay (`admin-ui/src/editor/coverage.ts`); `scripts/beacon-planner/coverage.py`; `tools/sim-lab/indooro_sim/plan_eval/coverage.py` | `tools/sim-lab/tests/plan_eval/test_coverage_vectors.py`; `extra-tests.yaml` path filter |
| Layout document validation | Java `LayoutDocumentValidator` | `tools/sim-lab/indooro_sim/storegen` copy | `LayoutDocumentParityTest.java` + `tools/sim-lab/storegen/parity` |
| Route order | Java `RouteOrderRule.java`, `spatial/vectors/route-order.json` | Swift/web: not covered by vectors (UNVERIFIED) | Java only |

Rule of thumb: edit the vectors first, run `run_vectors.py --check`, then every consumer's test. The spec of record is `openspec/specs/spatial-store-model/spec.md` (and `recording-format`, `ble-channel-model`).

## 5 Gates, field flow, synthetic vs real

**Benchmark gate** (`.github/workflows/benchmark.yaml`): builds `indooro-replay` (stamped by `scripts/ci/stamp-replay-build.sh`), runs `simlab benchmark run --suite smoke`, then `simlab benchmark check`. Nightly and PRs labelled `run-benchmark` also run `scoring` and `store-families`. Triggers: paths under IndooroKit `Sources/**`, `swift/indooro-EinkaeuferFinal/Positioning/**`, `tools/sim-lab/**`, `recording/**`, `spatial/**`. Exit 2 invalid input, 3 replay/generation failure, 4 regression, 5 baseline stale. Baseline: `tools/sim-lab/benchmark/baseline.json`, tolerances in `regression-rule.json`, history in `tools/sim-lab/benchmark/BASELINE.md` (revision 3). Regenerate only deliberately: `simlab benchmark baseline --from RESULT --reason TEXT` in a reviewed commit; `tools/sim-lab/benchmark/check_baseline_revision.py` (CI step `baseline-revision-check`) requires the revision to increase. Never regenerate to silence a failure without a stated cause (e.g. a pipeline behaviour change).

**Simulated-output gate**: `tools/sim-lab/generated-outputs.json` registers every committed generated file; `scripts/ci/check_simulated_outputs.py --check-register|--tier pr|slow` regenerates and compares. It requires pinned numpy/scipy/matplotlib/pandas versions from `tools/sim-lab/constraints.txt`.

**Field-day flow** (`scripts/field/README.md`, protocol `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`):
1. record on the iOS app (writes `indooro-recording/3`, `origin: measured`);
2. `scripts/field/fetch_layout.py` get the store layout;
3. `scripts/field/validate_recording.py` (timeline, clock jumps, markers);
4. `scripts/field/anonymize_recording.py`, then `scripts/field/check_recording_anonymized.py` (violation = exit 1);
5. `scripts/field/import_recordings.py` (into the folder NavigationFixtures/recordings of the Swift app, created on import);
6. evaluate: `scripts/field/analyze_walk.sh` (one recording), `scripts/field/compare_positioning.sh` (strategies via `indooro-replay`), `scripts/field/positioning_verdict.py` (rule `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`, a proposal until the team confirms), `scripts/field/evaluate_field_day.sh`;
7. pilot metrics: `scripts/pilot-eval/evaluate.py`.
CI proves orchestration only: `scripts/field/stub_swift.py` replaces Swift in tests.

**Synthetic vs real**: WORKS as software, all inputs synthetic. No `origin: measured` file exists outside format fixtures (`recording/schema/samples/valid/v3-measured-*.jsonl`). Real-data-derived numbers are external only (UJI library dataset, Android, static points). Benchmark results, plan-eval, sensitivity and the GridBayes-vs-trilateration claims are simulated; simulator and filter share a model family, which favours the filter. Rule: no doc may present a simulated or synthetic number as real accuracy; label it `synthetic`/`simulated`. Guard: `node scripts/docs/check-benchmark-claims.mjs` (config `scripts/docs/benchmark-claims-check.json`), a lexical tripwire with a **narrow scope**: only `backend/indooro_server/src/test/resources/perf/**/*.md` and `tools/sim-lab/benchmark/corpus/README.md`. It does not scan `tools/sim-lab/docs/`, `docs/engineering/`, `docs/pilot-readiness/`. Labels there rely on convention.

## 6 How to …

**Add a field to the recording format**
1. `recording/schema/indooro-recording-3.schema.json` and the tables in `recording/README.md`.
2. Add valid and invalid samples under `recording/schema/samples/` and entries in `expectations.json`.
3. Update readers/writers: Swift `NavigationReplay.swift` (+ recorder), `tools/beacon-lab/src/data/import.ts`, `scripts/field/validate_recording.py`, `scripts/field/check_recording_anonymized.py` (denied-key list), `tools/sim-lab/indooro_sim/recording.py`.
4. Run: `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'`; `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`; `cd tools/beacon-lab && npx vitest run src/data`; `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter RecordingConformanceTests`; `pytest tools/sim-lab/tests -q`. The `simulated-outputs.yaml` gate may force regenerating committed simulated files.

**Change a spatial rule**
1. `spatial/reference/spatial_model.py` and the matching case in `spatial/vectors/*.json` (check `vectors.schema.json`).
2. `python3 -I spatial/reference/run_vectors.py --check` and the reference unit tests.
3. Each adopter from section 4 (Java `SpatialModel.java`, `admin-ui/src/editor/reachability.ts`, Swift graph, `tools/beacon-lab/src/spatial/spatialModel.ts`, `tools/sim-lab/indooro_sim/spatial.py`); run their vector tests.
4. Decide on the old rules in `StoreReadinessEvaluator`, `coverage.ts`, planner, lab `walkable.ts`; run `python3 -I spatial/reference/compare_legacy.py`.
5. Benchmark runs on `spatial/**` changes; a baseline change needs the procedure in section 5.

**Add a sim-lab scenario**
1. New `tools/sim-lab/scenarios/<id>.json` (schema `tools/sim-lab/scenarios/schema/indooro-sim-scenario-1.schema.json`; validate with `simlab validate`). `catalogue_ids()` globs the top-level `*.json`; subfolders (`crowd`, `motion`, `worlds` under `tools/sim-lab/scenarios`) are not scenarios.
2. Add the id to `ALL_IDS` (and the motion or crowd list) in `tools/sim-lab/tests/test_catalogue.py`; it asserts the exact set.
3. `pytest tools/sim-lab/tests -q`. If it enters a benchmark suite, add it in `tools/sim-lab/benchmark/corpus.json` and expect a baseline change.
4. Update `tools/sim-lab/README.md` and `tools/sim-lab/docs/MODEL.md` if parameters are new (parameter registry `tools/sim-lab/indooro_sim/params.py`, with source class).

**Add a field script with tests and test-inventory entry**
1. `scripts/field/<name>.py` (stdlib only, run with `python3 -I`) and `scripts/field/test_<name>.py` (unittest). Files named `test_*.py` are found by `scripts/ci/check_test_inventory.py`.
2. `scripts/field/` is already a prefix in `.github/test-inventory.json` (suite `field-tools`, workflow `field-tools.yaml`); a new top-level directory with tests needs its own suite entry (prefix, workflow, `command` that occurs literally in that workflow) or an `exempt` entry with a reason of at least 20 characters.
3. Add the path to the workflow `paths` filter if it is new; list the file in `scripts/field/README.md`.
4. Run `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` and `python3 scripts/ci/check_test_inventory.py`.

**Run the lab headless**
- Lab CLI: `cd tools/beacon-lab && npm ci && npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --origin synthetic` (output tagged `lab-approximation`; golden `tools/beacon-lab/samples/cli/expected-weighted-centroid.json`).
- Real Swift estimators: `swift build -c release --product indooro-replay` in IndooroKit, `export INDOORO_REPLAY_BIN=<path>`, then `simlab benchmark run --suite smoke --out out/smoke`. Local stamped build: see `tools/sim-lab/README.md` and reset `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/BuildStamp.swift` with `git checkout --` afterwards.
- Geometry only, no Swift: `simlab plan-eval ... --no-replay`.

## 7 Traps

- `spatial/DIVERGENCES.md` is stale. Backend `SpatialModel.java` and editor `reachability.ts` already exempt `anchor` and `poi`; `StoreReadinessEvaluator.blockedCells` still uses the old rule; Swift `IndoorGraph` still blocks on `poi` (allow-listed in `SpatialGridVectorTests`). Read the code, not the doc.
- Lab estimators (`tools/beacon-lab/src/positioning/algorithms.ts`, `tools/sim-lab/indooro_sim/estimators.py`) are approximations or prototypes, not ports of the Swift pipeline. Only Swift is used for decisions. No Swift-to-TS parity test exists.
- Node: `tools/beacon-lab/package.json` allows `^22.13 || ^24`; CI takes the version from `admin-ui/.nvmrc` (22.x). Goldens (`tools/beacon-lab/samples/cli`, `tools/beacon-lab/src/cli/golden.test.ts`) are produced on that version; use it locally. There is no root `.nvmrc`.
- Python: `tools/sim-lab` numbers depend on pinned numpy (golden digest in `tools/sim-lab/tests/test_recording.py`). Use a fresh venv (3.11+; CI uses 3.12; the team machine uses a 3.13 venv, whether `constraints.txt` resolves there is UNVERIFIED) and `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"`. `check_simulated_outputs.py` exits 2 on unpinned versions.
- Channel model has no Swift or backend consumer by design; do not wire estimators to `channel/`.
- Baseline revision 1 was produced locally, not on the CI runner (`tools/sim-lab/benchmark/BASELINE.md`).
- `tools/sim-lab/README.md` is partly stale (says benchmark is a follow-up; says 21 scenarios, `tools/sim-lab/scenarios` holds more files).
- `scripts/ci/stamp-replay-build.sh` rewrites a tracked file (`BuildStamp.swift`); do not commit that change.
- `scripts/search/derive_compound_candidates.py` has no test and no CI trigger.
- Dead, do not extend or fix: `scripts/orchestrator.js` and `scripts/programB.js` (only root `package.json` scripts `start:a`, `start:b`; they target index `my-index`, the backend uses `products`/`products_live`); `Beacons/` (early BLE dashboard experiment); `convert_to_ndjson.py` (one-off converter; its output `demoproducts.ndjson` IS live test data for Java tests); tracked `.backend.pid`. `scripts/ios/add_*.rb` are historical one-shots (LEGACY).
- Media projects, not part of the product, own README/AGENTS apply: `indooro-motion/` (Remotion; `indooro-motion/AGENTS.md`, `indooro-motion/README.md`) and `indooro-ad-v2/` (Remotion ad; `indooro-ad-v2/README.md`).

## 8 Tests

- Python stdlib suites (`recording`, `spatial`, `channel`, `scripts/*`): `python3 -I -m unittest discover -s <dir> -p 'test_*.py'`; seconds, no services.
- `pytest tools/sim-lab/tests -q`: needs the pinned venv; tests marked `dataset` skip without the `research-data` folder; the slow tier (experiments) runs nightly (~11 min).
- Beacon-lab: `cd tools/beacon-lab && npm ci && npm test && npm run typecheck`; e2e `npm run test:e2e` (Playwright).
- Swift: `swift test` in IndooroKit; locally fails with 40 fixture-path failures on Xcode 27.2 (`TestFixtures.swift` bundle path); CI is green.
- Benchmark: needs the `indooro-replay` binary (section 6).
- Test inventory: `python3 scripts/ci/check_test_inventory.py` (every test file needs a suite prefix or exempt entry).
- Doc guards: `node --test "scripts/docs/*.test.mjs" && node scripts/docs/check-doc-references.mjs`.

## 9 Read next

- Specs: `openspec/specs/recording-format/spec.md`, `spatial-store-model`, `ble-channel-model`, `positioning-benchmark`, `simulation-lab`, `benchmark-documentation-claims`, `beacon-placement-planning`, `pilot-evaluation`, `ops-script-tests`, `field-recording-validation`, `recording-anonymisation` (each `openspec/specs/<name>/spec.md`).
- Docs: `tools/sim-lab/docs/BENCHMARK.md`, `tools/sim-lab/docs/MODEL.md`, `tools/beacon-lab/README.md`, `scripts/field/README.md`, `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md`, `docs/pilot-readiness/hardware/PLANNER.md`, `docs/pilot-readiness/evaluation/METHOD.md`.
- Other agent pages in `docs/agents/` (iOS positioning, backend readiness) once written.

## 10 MCP adapter (local, with write levels)

`mcp/indooro-mcp`: stdio MCP server over the admin REST API, loopback only, with the rights of one signed-in staff user. Six read tools always; write tools depend on `INDOORO_MCP_WRITE_LEVEL` (`off` default, `edit`, `full`; owner decision 2026-12-18, change `openspec/changes/archive/2026-12-18-extend-admin-mcp-write-tools`). `edit`: store, product, beacon, category, offer, import and layout tools (`save_layout_version` never activates; `apply_product_import` is two-step). `full` adds release, withdraw, archive, layout activation and restore, product delete, beacon archive, import rollback and offer withdraw, all two-step: a call without `confirm_token` returns a preview and a one-time token (10 minutes, bound to tool and arguments, in memory), the call with the token executes. `INDOORO_MCP_ALLOW_PREPARE=true` with level `off` lists only `prepare_product_import`. Tools above the level are not listed and refuse a direct call. Every write logs one line to stderr. Entry points: `mcp/indooro-mcp/run.sh` (reads credentials from the local `.env`, prints nothing), `mcp/indooro-mcp/claude-mcp.example.json` (client config), `mcp/indooro-mcp/smoke/smoke.py` (read smoke; `smoke.py write` runs every write tool on a `TEST-` store against the local stack). Code: `ReadTools`, `PrepareTools`, `EditTools`, `FullTools` (logic), `McpTools`, `McpEditTools`, `McpFullTools` (MCP binding), `WriteLevel` and `WriteGate` (level), `ConfirmTokens`, `WriteContext` (two-step flow), `WriteLog`. Not wired into any product and not deployed; remote use is only a plan in the README. Prompt injection through database text is a known risk (README, Limits). Spec: `openspec/specs/admin-mcp-access/spec.md`. Project skill for using it from a chat: `.claude/skills/indooro-admin/SKILL.md` (setup check, read first, every two-step preview shown to the user before the token is used, backend rules for categories, layout codes, beacons, readiness and imports). Start, levels, try it and limits: `mcp/indooro-mcp/README.md`. Tests: `docs/agents/TESTING.md`.
