# Engineering Program: architecture decisions

Status: decided by the program lead session on 2026-12-05, base `origin/main` `61a3ab4d`. Items marked **TEAM** need team confirmation before the dependent change is merged. Evidence: `audit/01`–`04`, `research/*`.

Each decision: problem, alternatives, decision, reasons, consequences, risks, migration, open points.

## AD-1 Product metric: aisle correctness and stability before mean error

- **Problem.** The stated target is "4–5 m". In the demo supermarket (`backend/.../default-layout.json`) aisles are 2 m wide and shelf blocks 3–5 m deep. A 4 m error across an aisle puts the customer in the wrong aisle; a 4 m error along the aisle is harmless. Mean error does not separate the two.
- **Alternatives.** (a) keep metres only, (b) aisle/zone metrics only, (c) both.
- **Decision.** Primary acceptance metrics are: correct-aisle rate, wrong-aisle rate (shown in a different aisle than the true one), jump rate, failure rate and time to first fix. Median/P90/P95 error stay as secondary metrics. Along-aisle and cross-aisle error are reported separately. Definitions live in one place (`spatial-store-model` aisle segmentation, AD-4; metric definitions in `positioning-benchmark`).
- **Reasons.** Product goal is "reach the right shelf"; routing needs the right aisle and a stable position. ISO/IEC 18305 lists zone detection probability as a metric (secondary source, see `research/positioning-methods.md`).
- **Consequences.** iOS replay metrics, lab metrics and field statistics need the aisle metric (today only `scripts/field/field_stats.py` has one, driven by a hand-written aisle table).
- **Risks.** Aisle segmentation of irregular layouts is ambiguous; open areas have no aisle. Metric is computed only on epochs whose truth lies in an aisle.
- **Open.** Target values are set only after the first benchmark baseline exists (simulation) and after the first real recordings (field). No number is promised now.

## AD-2 Positioning: add a grid Bayes filter behind a strategy interface; keep the current pipeline as baseline

- **Problem.** Audit 01: one algorithm (`PositioningPipeline.tick`): distance inversion with fixed −72 dBm / n = 2.8, Kalman on distance (gain 0.068, seconds of lag), Gauss-Newton trilateration, EMA, jump gate, nearest-edge projection. Confirmed defects: frozen marker under three beacons, aisle chosen by lateral solver error, delayed teleport on aisle change, no use of the map in estimation, no per-device or per-beacon calibration. The "shadow engine" runs the same maths, so the planned comparison cannot show a gain.
- **Alternatives.**
  1. Tune the current pipeline (robust solver, better filters).
  2. Fingerprinting (kNN). Best published BLE accuracy, but needs a site survey per store and re-surveys after layout changes; contradicts the low-effort onboarding goal.
  3. Particle filter with map constraints and PDR.
  4. Discrete Bayes filter (HMM) over the walkable 1 m cells with a forward RSSI likelihood.
- **Decision.** Option 4 as the new estimator `GridBayesEstimator`, implemented in Swift in `IndooroNavigation`, selected through a new `PositionEstimating` strategy protocol. The current pipeline becomes strategy `trilateration` and stays the default until the benchmark and field gates pass. Option 1 is limited to confirmed defect fixes. Option 3 is not built now: the grid filter gives the same map constraint deterministically (no particle depletion, reproducible replays) at trivial cost (about 1 500 cells × 40 beacons per second).
- **Reasons.**
  - No distance inversion: the likelihood compares measured RSSI with the expected RSSI per cell, so a weak far beacon adds little information instead of a large distance error.
  - Shelves block movement in the motion model, so the estimate cannot tunnel through a shelf; an aisle change needs evidence over several seconds.
  - The posterior gives an aisle probability and an honest confidence for free.
  - Works with one or two beacons (posterior gets wider) instead of freezing.
  - Needs only what onboarding already produces: layout, beacon coordinates, and two signal parameters. No survey.
  - A common RSSI offset (device model, TX power setting) is removed per epoch and learned online.
  - Feasibility experiment (`tools/sim-lab`, synthetic, model mismatch between simulator and estimator on purpose): see `research/beacon-signal/RESULTS.md` sections 1 and 2.3. Simulation shows a ranking, not real accuracy.
- **Consequences.** New pure-Swift module code plus tests; replay and comparison CLI generalised to N strategies; `PositionSnapshot` gains aisle id, aisle probability and a positional spread. UI and routing consume confidence (AD-3).
- **Risks.** Model mismatch (wrong n, shelf loss) gives confident wrong posteriors: mitigated by a deliberately large observation sigma (successive samples are correlated), a probability floor for recovery, online offset learning and the commissioning walk (AD-9). CoreLocation `rssi` semantics are averaged by iOS with undocumented window. Real-data validation is still missing.
- **Migration.** Flag `positioningStrategy` (default `trilateration`). Switch only by a later change with field evidence (`POSITIONING_DECISION.md` rule extended to strategies).
- **Open.** Whether the beacon firmware can send a second, non-iBeacon frame for raw per-packet RSSI through CoreBluetooth (hardware not chosen).

## AD-3 Navigation consumes confidence and aisle state

- **Decision.** Routing and UI get three inputs from the estimator: point estimate, spread radius, aisle posterior. Rules: off-route needs the aisle posterior of the route's aisle to drop below a threshold for a hold time (not only a distance); the map shows spread as a halo and never shows a precise dot when the spread exceeds a threshold; under low confidence the app falls back to the existing guided-tour text ("Gang X, Regal Y"). Thresholds are provisional until benchmark and field data exist.
- **Reasons.** A wrong confident dot is the worst failure for trust; the existing single off-route rule (4.0 m / 2.5 s) reacts to lateral noise.

## AD-4 One spatial model, derived, with conformance vectors

- **Problem.** Walkable area is implicit and implemented four times with differences (Swift `IndoorGraph`, Java readiness evaluator, customer web `route.js`, lab `planning/walkable.ts`, now Python): anchors block in Java but not in Swift; rotated elements use the bounding box in Java. Aisles are not objects. No reachability check exists anywhere.
- **Alternatives.** (a) Store a routing graph in the layout document, (b) one shared library, (c) one written specification plus shared test vectors that every implementation must pass.
- **Decision.** (c). The layout JSON stays the single stored source. Everything else is derived by a specified, deterministic algorithm: blocked cells, walkable cells, connected components, shelf access cells, aisle segments (id, orientation, cells). The rules live in a new capability `spatial-store-model`; vectors live in `spatial/vectors/*.json` (layout in, derived model out) and are executed by Swift, Java, Python and TypeScript tests. Precedent: `scripts/beacon-planner/fixtures/vectors.json` and `readiness/coverage-rule.json`.
- **Reasons.** Four languages cannot share code; a stored graph would be a second source of truth that drifts from the layout.
- **Consequences.** Layout schema changes are minimal and additive: optional top-level `coordinateSystem` note is not added; "1 unit = 1 m, origin top-left, y down" becomes a normative requirement instead of a convention. Sub-metre geometry is allowed (elements already use fractional coordinates); the derivation rasterises to 1 m cells (a later change may refine to 0.5 m; vectors carry the cell size).
- **Migration.** Existing implementations are aligned one by one; behaviour differences found by the vectors are fixed in the owning component.

## AD-5 Recording format is the hub between app, simulation, lab and external data

- **Problem.** `indooro-recording/2` exists with three independent parsers (Swift, TS, Python). Provenance is only `real|synthetic` in the lab; external datasets and simulator parameters have no place; the lab does not know the `shadow` line or role `exploration` from PR #226.
- **Decision.** Keep JSON Lines and stay backward compatible: `indooro-recording/3` adds to the `session` line `origin` (`measured` | `external` | `simulated`), `receiver`, `environment`, `source` (dataset citation and licence, or simulator name, version, seed and parameter hash) and optional `beacons[]` configuration; adds optional `truth.kind` (`marker` | `continuous`). A JSON Schema plus valid/invalid sample files are the conformance suite for all parsers. Readers accept `/2` unchanged (origin defaults to `measured` unless the file name rule `synthetic-`/`rehearsal-` applies).
- **Reasons.** Real iOS algorithms then run on simulated and external data without a second implementation; every number keeps its origin label end to end.
- **Risks.** PR #226 changes the recorder; the format change is sequenced after its merge (TEAM).

## AD-6 Simulation Lab: Python generator, real Swift estimators, existing browser lab for viewing

- **Problem.** The browser lab's generator has i.i.d. noise only and hard-coded walks; its algorithms are independent re-implementations; there is no headless benchmark and no quality gate; the Swift replay runs only on macOS.
- **Alternatives.** (a) Extend the TypeScript lab generator and re-implement the new estimator in TS, (b) all in Swift, (c) Python generator + Swift estimators + TS viewer.
- **Decision.** (c).
  - `tools/sim-lab` (Python, numpy): signal model, layouts, walkers, scenarios, dataset adapters, benchmark runner. Python is already the language of `scripts/field` and the natural tool for the research experiments. Output is recordings (AD-5).
  - The estimators under test are the Swift ones, run through a headless Swift CLI on the recordings. Python estimators in `tools/sim-lab` are research prototypes and are labelled so.
  - `tools/beacon-lab` stays the viewer and report tool; it learns the new origin labels, aisle metric and benchmark result import. Its own algorithms remain "lab approximations" and are not used for decisions.
- **Reasons.** No second source of algorithm truth; each tool keeps its strength.
- **Consequences.** Requires the Swift core to build on Linux (AD-7) so cloud sessions and CI can run benchmarks.
- **Signal model.** Log-distance + shelf attenuation along the direct line + body shadowing + spatially correlated shadowing (Gudmundson) + per-packet fast fading + device and beacon offsets + advertising interval, packet loss, sensitivity + iOS 1 Hz ranging aggregation. Parameters and sources: `research/beacon-signal/PARAMETERS.md`. No ray tracing: the parameters of a ray tracer (materials, stock) are unknown, so it would add complexity without validity.
- **Anti-circularity rules.** Simulator and estimator never share parameter objects; benchmark scenarios include mismatched parameters (n, shelf loss model, device offset), tuning scenarios and scoring scenarios use different layouts and seeds, and every report states "simulated".

## AD-7 Swift navigation core must build and test on Linux

- **Problem.** `IndooroNavigation` and `IndooroModels` import `simd` and `CoreGraphics`; nothing compiles with the open-source toolchain. Cloud sessions and normal CI runners cannot test the positioning code.
- **Decision.** Replace `simd` use (four functions) with a small internal vector type or shim and `CoreGraphics` types with Foundation/own types in `IndooroModels` and `IndooroNavigation` (and `IndooroPositioning` protocol layer where it only depends on those); add a Linux CI job (`swift:6.x` container) running these targets' tests and the replay CLI. Apple-only targets stay macOS-only.
- **Reasons.** This is the precondition for cloud implementation of AD-2 and AD-6.
- **Risks.** Float results may differ in the last bits between platforms; replay baselines use tolerances. The claim "works on iOS" still needs macOS CI and devices.
- **Also in this change.** Delete the verbatim copy `Positioning/Engine` and duplicated test helpers (its README asks for it), deterministic tie-break in `nearestNode`. Sequenced after PR #226 (TEAM).

## AD-8 Beacon registry is the single source of beacon identity and radio configuration

- **Problem.** Identity is stored twice (table `beacons`, copy inside each layout beacon element); the planner uses a placeholder UUID that readiness blocks; `updateBeacon` does not touch layouts; the table has no measured power, interval, height or battery date; the app assumes −72 dBm for every beacon.
- **Decision.** The registry row is the source of identity and radio configuration (new columns: measured power at 1 m, TX power setting, advertising interval, mount height, battery date, hardware model). Layout beacon elements keep position and reference the registry (`beaconDbId`); the mobile layout response is enriched server-side with identity and radio configuration at read time, in the fields the app already reads, so old app builds keep working. Legacy identity copies inside stored layouts are tolerated on read and ignored when a reference exists.
- **Consequences.** Estimators get per-beacon measured power; readiness loses a class of mismatch findings; planner output imports as "unbound positions" that are bound to registry beacons.
- **Migration.** Flyway migration with nullable columns; a one-time binder fills `beaconDbId` from matching identities. **TEAM** (backend owner).

## AD-9 Commissioning walk closes the loop between installation, calibration and readiness

- **Decision.** After beacons are mounted, one recorded walk with ground truth (QR anchors already exist: `add-qr-anchor-positioning`; truth markers otherwise) is analysed by `tools/sim-lab`: per beacon heard/not heard, residual against the model (detects swapped, misplaced or dead beacons), fitted store parameters (reference RSSI, exponent, shelf loss), and replayed accuracy. The result is a commissioning report file that the store readiness shows as a stage ("field-verified"). Simulated coverage is never shown as field-verified.
- **Reasons.** Converts the one unavoidable site visit into calibration data and a release criterion.

## AD-10 Floor plan digitalisation: deterministic, vector first, human in the loop

- **Problem.** Drawing the layout is the largest manual effort (3–4 h survey for two people plus drawing); only a PNG/JPEG underlay exists.
- **Alternatives.** (a) AI detection on images, (b) deterministic vector extraction (SVG, vector PDF, DXF) with a review step, (c) underlay only.
- **Decision.** Three quality tiers. Tier A vector plan (SVG, vector PDF, DXF): extract rectangles/closed polylines, classify by size and layer into shelf candidates and walls, scale by two reference points or the drawing's unit, snap to the grid, present as *proposals* that the operator accepts, edits or rejects in the editor. Tier B raster plan (scan, photo): underlay with two-point scale calibration and an assisted "trace rectangle rows" tool (repeat a shelf along a line); optional deterministic line detection is an experiment, not a promise. Tier C no plan: manual survey with the existing checklist. No AI model: results must be reproducible, explainable and reviewable, and wrong shelves are worse than missing ones.
- **Consequences.** Import never writes an active layout; it creates a draft with proposal flags; reachability validation (AD-4) runs on the draft.

## AD-11 Readiness becomes staged and covers geometry

- **Decision.** Add severity INFO and stages: `DATA_COMPLETE` (today's checks) → `ROUTABLE` (reachability, connectivity, entrance, access cells) → `COVERAGE_PLANNED` (planner rule or simulated benchmark attached) → `FIELD_VERIFIED` (commissioning report) → `RELEASED`. Release keeps working without readiness (existing design), but releasing below `ROUTABLE` needs an explicit override with reason in the audit log. **TEAM** (changes operator workflow).

## AD-12 Catalogue re-import is a session with preview

- **Decision.** Import becomes a two-step session: dry-run diff against the store's current catalogue (new, changed, unchanged, missing, invalid, shelf not found including fach/reihe bounds) → apply with optional removal of missing products → one-step rollback to the previous snapshot. Stable product identity rule per store (retailer article number). The bulk endpoint validates `layoutCode` against the active layout server-side.

## Amendments after independent review (2026-12-05, `review/CODEX-REVIEW-1.md`)

These amendments are binding and override the text above where they differ.

- **AD-1.** The aisle metric is a four-way partition over epochs whose truth lies in a labelled aisle: correct,
  wrong, undecided (estimate in an unlabelled cell), failed (no valid estimate). All four are reported together.
  Confidence calibration (reported aisle probability and spread radius against observed frequency) is a metric of
  its own.
- **AD-2.** The evidence for the grid Bayes filter is weak: simulator and estimator share the model family, the
  walker moves on the same cells the filter uses, one layout, and the Python baseline is not the Swift pipeline
  (the app's primary input, CoreLocation `accuracy`, is missing from the simulation). The decision is therefore
  limited to: build `gridBayes` as a **candidate** behind the strategy interface and a flag. Whether it becomes
  the default is decided only by the benchmark on the real Swift code over several layouts **and** by real
  iPhone recordings. A simple weighted-centroid strategy is added to the benchmark as a second reference
  (it was competitive on the external data).
- **AD-3.** Navigation does not act on the aisle posterior until its calibration is measured. All behaviour that
  trusts the posterior is behind a flag, default off. For `trilateration` there is no aisle posterior.
- **AD-4.** The blocking rule keeps the existing Swift rotated-rectangle overlap test (no centre sampling). Cells
  outside the store outline are not walkable. Adoption of the model per language is owned by the consuming
  changes (Swift: EP-04/EP-06, backend and editor: EP-12, simulator: EP-08, lab: EP-11).
- **AD-5.** A recording without explicit origin is `unknown`, never `measured`. File names do not carry
  provenance. `unknown` can never count as measured evidence.
- **AD-7.** "Core builds on Linux" means the IndooroKit targets needed by the headless replay CLI. The root
  package and the app stay macOS-only.
- **AD-9 / AD-11.** Field verification is bound to what was tested: beacon identity, position, radio settings
  and positioning-profile revision are part of the evidence fingerprint. A report status is not evidence;
  accuracy metrics against a team-decided criterion are. Profile validation uses a held-out walk.
- **AD-12.** Rollback restores only documents unchanged since the import (full-document hash) and reports the
  rest. Shelf capacity (`fach`/`reihe`) has no authoritative data; only the format is checked.

## Rejected for now

- Android, UWB, ARKit-based positioning, server-side positioning, per-store fingerprint surveys, AI floor-plan recognition, a new dashboard.
