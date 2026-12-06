## Context

AD-9 asks for one recorded walk with ground truth, analysed by `tools/sim-lab`, giving per-beacon verdicts, fitted store parameters, replayed accuracy and a report that readiness can show as a stage. This design makes that implementable. Two halves are kept apart on purpose:

| Half | What | Where | Tag |
| --- | --- | --- | --- |
| Offline tool | `simlab commission`, report schema, fixtures, simulated and UJI validation, backend resource, OpenAPI | Linux, cloud | none |
| In-store execution | placing markers, walking, recording with an iPhone, checking beacons physically, activating the profile | store, devices, people | `(Gerät: iPhone + Beacons)`, `(Mensch: ...)` |
| App glue | profile client, optional anchor truth line | macOS/Xcode | `(Lokal: macOS/Xcode)` |

No number in this design is a result. Defaults are provisional rules with an evidence class (OWN measured by the team, EXT external dataset, LIT literature, ASM assumption, SIM simulation) as defined in `docs/engineering/research/beacon-signal/PARAMETERS.md`. Every numeric default here is ASM unless stated.

## Goals / Non-Goals

- Goals: turn fit and validation walks into (1) per-beacon verdicts, (2) store parameters with intervals, (3) a coverage map, (4) replay accuracy of all strategies, (5) a stored positioning profile and an evidence record. Work end to end on simulated and UJI data first.
- Non-goals: beacon placement (EP-17), default strategy change, automatic activation, field claims, drift monitoring, firmware changes, an editor UI.

## Decisions

### D1 Inputs

- Recordings in `indooro-recording/3` (EP-03) with `session.origin`, optional `session.beacons[]` and `truth.kind`; format `/2` resolves to origin `unknown` (EP-03, `recording/README.md` section Origin resolution; the file name never counts) and is always refused: `unknown` is never measured evidence and there is no flag that upgrades it. Field recordings are usable only after the iOS recorder writes `/3` with `origin: measured` (EP-03 task 7.1, macOS).
- Layout JSON (`layout-<site>.json`) via the spatial-model reader of EP-02/EP-08: beacon positions (x, y), shelf elements.
- Site file `sites/<site>.md` marker table (`| Marker | x_m | y_m | Beschreibung |`); a truth line with `marker` is matched by name, a truth line without `marker` by coordinate within 0.5 m of a marker, otherwise it is used as a free truth point and marked `free`.
- Receiver: the report records the device model from the session header. A fit is valid for that receiver only (D4). Use `--validation-recording` for the separate walk, or specify validation time ranges. Reject overlapping fit and validation samples or mismatched receiver models.

### D2 Walk plan (in-store, no code)

The walk reuses `MEASUREMENT_PROTOCOL.md` scenarios S1 (standing windows, at least four markers, at least 60 s each) and S2 (loop over `M1..Mn`). Additions for commissioning, documented in `docs/pilot-readiness/hardware/COMMISSIONING_WALK.md`: Record a second walk with the same receiver model, or reserve explicit time ranges separated from all fit windows.

- Markers SHALL include at least one marker within 3 m of every installed beacon (so each beacon can be judged); the checklist asks the team to choose them from the layout. Where this is impossible the beacon gets the verdict `insufficient data`.
- One extra standing window at one marker with the phone in a pocket or bag to show the body/pocket effect (diagnostic only, not used in the fit).
- A QR anchor (`add-qr-anchor-positioning`) may stand in for a marker only when the recorder writes a truth line for the scan (task 8.1, DEBUG). Until then markers are used.
- Roles: operator (walks and records), assistant (checks markers, notes beacon observations, reads beacon labels). Duration estimate is left to the dry run (no figure promised).

### D3 Observations and windows

A window is the time between a truth line at marker `m` and the next truth line or the end of standing (S1: 60 s or more; ticks from the first 5 s are dropped as settling, provisional). Per window and beacon the tool computes: number of samples, mean RSSI of samples, number of expected sample slots (from the session's ranging rate, or the median inter-sample time), and heard fraction. A beacon is `heard` in a window when it has at least `minSamplesHeard = 3` samples. Windows from the walking loop are used only for D7 diagnostics (hot spots) and D9 replay, never for the parameter fit, because the truth between markers is interpolated.

### D4 Model and fit

Observation model per window `w` at known position `p_w` and beacon `j` (position `b_j`): `mean_RSSI = P0 + o_j − 10 n log10(max(d_wj, d0)) − S · k_wj + ε`, with `d0 = 0.3` m, `k_wj` = number of shelf elements crossed by the line of sight (sampled every 0.2 m, the same function as `add-grid-bayes-position-estimator` D4), `S` = shelf loss per element, capped at 24 dB total (same cap), `o_j` per-beacon offset with a sum constraint (median of `o_j` = 0), `ε` residual. `P0` therefore is a store-wide reference RSSI that includes the receiver offset, and `o_j` captures the difference of each beacon (power, mounting, orientation).

Fit: iteratively reweighted least squares with the Huber loss (threshold `1.345 · MAD-scale`), starting from the defaults of `StoreRadioProfile`. Windows where a beacon is silent are not dropped: silence is handled by the detection model D5. Parameter bounds (provisional): `n` in [1.2, 4.0], `S` in [0, 8] dB, `|o_j|` in [0, 15] dB. A parameter on a bound is reported with `atBound: true` and the profile endpoint refuses to activate it without an override reason (D11).

Identifiability: with a single receiver and fixed marker set, `P0` and `n` are only separable when distances span a range; the tool computes the spread of `log10(d)` over used pairs and reports `identifiable: false` for `n` when the spread is below `minLogDistanceSpread` (provisional 0.3) and keeps the default for `n` in that case.

### D5 Detection model (silence)

A silent beacon in a window where the model predicts a mean far above the receiver threshold is evidence for a dead or blocked beacon; silence where the prediction is near the threshold is normal. The tool fits a probit model of the heard fraction against predicted mean RSSI: `P(heard fraction ≥ 0.5) = Φ((mean − θ) / τ)` with `θ` (effective threshold) and `τ` (width) fitted by maximum likelihood on windows of beacons that are `heard` at least once (so dead beacons do not bias the threshold). Defaults on failure to converge: `θ = −95 dBm` (LIT), `τ = 6 dB` (ASM; the same constants as `detectionThresholdDBm` and `missSigmaDB` of EP-06). `θ` and `τ` are reported with intervals and mapped to `detectionThresholdDBm` and `missSigmaDB` of the profile.

### D6 Intervals

Percentile bootstrap resampling markers (blocks of all windows of one marker), `B = 1000` (provisional), fixed seed given by `--seed`, level 90 % (provisional). With fewer than 6 markers the tool reports intervals as `unreliable: true` (very few blocks) and the profile cannot be activated without override. The report lists the interval for each store parameter and each `o_j`.

### D7 Beacon diagnostics

Each beacon gets one verdict from this list, decided in this order:

1. `insufficient data`: fewer than `minWindowsPerBeacon = 3` windows within `maxUsefulDistance` (predicted mean above `θ + τ`) of it.
2. `dead`: silent (no heard window) in all windows where the prediction is above `θ + 2τ` and at least `minWindowsPerBeacon` such windows exist.
3. `swapped with <other>`: the swap of the two beacons' positions (names exchanged) improves the Huber objective of both by more than `swapGain` (relative gain, provisional 0.5 of the combined residual) and leaves all others unchanged within noise.
4. `misplaced`: a grid search over walkable cells (1 m) for the position that minimises the beacon's residual gives an improvement of the objective of more than `moveGain` (provisional 0.5) and a displacement of at least `minDisplacement` (provisional 3 m). The report gives the suggested position as a suggestion only; the tool never edits the layout.
5. `wrong power`: `|o_j|` above `max(6 dB, 3 · robust scale of the o_j)` (provisional) while the position test (4) does not apply. The report suggests a `measuredPowerDbm` correction `P0 + o_j`, labelled as suggestion and as including the receiver offset.
6. `ok`.

A beacon not in the layout but heard (foreign iBeacon) is listed as `unknown beacon` with its identity (existing `walk_report.py` logic is reused for the matching, not the verdicts).

Thresholds in this decision are provisional. They are tuned on the simulated scenarios of EP-08 (dead, mis-placed, wrong measured power, swapped) with the rule: detection rate of injected faults and false-alarm rate on clean runs are reported per scenario and seed; a threshold change must state both. No target rates are fixed here; the team sets them after the first simulated report (open question 2).

### D8 Coverage map

On the walkable cells of the layout the tool predicts, with the fitted model and the detection model, how many beacons are audible (`predicted mean ≥ θ + τ`, dead beacons removed). Cells with fewer than three audible beacons are `thin`. The map is a GeoJSON-like list of cells plus an SVG, labelled „Modellprognose mit Feldkalibrierung“ for model cells and „gemessen“ only for cells that contain a marker. The coverage rule of the planner (`scripts/beacon-planner`) is not changed.

### D9 Replay accuracy

For every registered strategy, replay both default and fitted profiles on a second held-out walk or on held-out segments separated in time. Record disjoint fit and validation sessions or time ranges, use the same receiver model, and freeze the fit before replaying validation. Report P50/P90 error at truth, correct-aisle and wrong-aisle shares and failure rate. Use the EP-09 metric library when available or equivalent definitions in a minimal wrapper labelled `metricsSource: "minimal"`. In-sample or leave-one-marker-out diagnostics do not qualify as validation evidence.

### D10 Report `indooro-commissioning-report/1`

JSON Schema in `tools/sim-lab/commission/schema/`. Top level: `schema`, `generator` (name, version, git hash), `inputs` (recording hashes, layout hash, site file hash, device model, session ids), `origin` (`measured` | `external` | `simulated`, copied from the recordings; mixed origins are refused), `parameters` (value, interval, `atBound`, `identifiable`, class OWN/EXT/SIM/ASM for the origin), `beacons[]` (verdict, offset with interval, windows used, suggestions), `detection`, `coverage`, `replay`, `warnings`, `status` (`ok` | `partial` | `insufficient-data`), `labels` (fixed German sentence per origin: `measured` „Feldmessung“; `external` „Fremddaten, keine Messung im Markt“; `simulated` „Modellprognose, keine Messung“), `evidence` (D12). A Markdown report with the same facts is generated from the JSON. JSON is canonical: all floats rounded to 6 digits and keys sorted, so the same input and seed give identical bytes.

Refusal rule: `insufficient-data` when fewer than 4 markers have a window of at least 60 s (protocol minimum), or when fewer than 3 beacons have any heard window. In that case no parameters are written, the profile payload is absent and the report lists what is missing. `partial` when some beacons are `insufficient data` but the store-wide fit is possible.

### D11 Positioning profile resource (backend)

Table `store_positioning_profile` (store id, receiver model, version number, status `DRAFT` | `ACTIVE` | `RETIRED`, origin, created at/by, source report hash, values: reference RSSI, path loss exponent, shelf loss per element, detection threshold, miss sigma, `per_beacon_reference_rssi` as a JSON object keyed by beacon identity, override reason nullable). Migration takes the next free Flyway version at implementation time (V21 is latest on `eng/integration` as of 2026-12-06; V22, V23, V25 are reserved by open PRs; EP-14 and EP-16 also add one).

- `PUT /api/stores/{storeId}/positioning-profile` (`@RolesAllowed` as in `StoreReadinessResource`: admin, region-manager, store-manager) creates a `DRAFT` from a report-derived payload. Server validation: ranges (provisional: reference RSSI −90..−30, exponent 1.2..4.0, shelf loss 0..8, threshold −110..−70, miss sigma 1..15), origin `measured` required for activation, `status ok` of the source report required unless an override reason is given.
- `POST /api/stores/{storeId}/positioning-profile/{version}/activate` makes it `ACTIVE` and retires the previous one for the same store and receiver model. Activation is an explicit human step (`(Mensch: ...)`) with an audit entry; the tool never activates.
- `GET /api/mobile/stores/{storeId}/positioning-profile` (`@PermitAll`, like the other mobile read endpoints) requires the receiver model and returns its active profile or 404. Only radio parameters are exposed; no report details, no hashes of recordings.
- Simulated or external profiles may be stored as `DRAFT` for tests but cannot be activated for a store (HTTP 409 with code `PROFILE_ORIGIN_NOT_MEASURED`).
- OpenAPI in `api/openapi` is updated, the existing contract tests are extended.

### D12 Evidence for EP-16

The report carries an evidence envelope with report hash, measured origin when applicable, receiver model, tested beacon and profile configuration, held-out recording hashes and truth, the accuracy metrics, and pass/fail against the criterion in `add-staged-store-readiness` (pending if thresholds are unset). Report status describes generation only. The measured `indooro-recording/3` validation recording supplies the evidence provenance. Attachment as `FIELD_VERIFICATION` needs EP-16 merged and uses its evidence endpoint and policy, including its audited manual confirmation while thresholds are pending. Producing the report and envelope can finish independently.

### D13 iOS consumption

`PositioningProfileClient` in `IndooroKit` (decoding and mapping to `StoreRadioProfile` are pure code and testable on Linux) fetches `GET /api/mobile/stores/{storeId}/positioning-profile` after the layout fetch, requests the receiver model and caches it by model and layout version, and passes it to the `gridBayes` strategy at construction. 404 or a decoding error means the defaults of EP-06; the `trilateration` strategy ignores it. A profile with `status != ACTIVE` is never delivered. Per-beacon reference RSSI has precedence level 3 of EP-06 D9 (below registry power and the advertised power byte).

### D14 Validation without field data

- Simulated: scenarios of EP-08 (nominal, dead, mis-placed, wrong power, swapped, device offset). Parameter recovery: the 90 % bootstrap interval covers the injected truth in at least `coverageTolerance` of seeds (the nominal level minus a slack set after the first run, provisional); fault detection and false-alarm rates per scenario as in D7.
- External: UJI library data (EP-10, static fingerprints at known points play the role of marker windows): the fitted model has a better held-out log-likelihood than the default profile (relative statement, no absolute value fixed).
- Circularity guard: the fit uses the same signal model family as the simulator; therefore a second test generates data with a different shadowing model (heavier tails, different shelf rule) and checks that the tool degrades gracefully (wider intervals, no confident wrong verdict) instead of passing silently.

## Risks / Trade-offs

- A fit on one device and one day describes that setup. Validate on a second walk or time-separated held-out segments with the same receiver model and record that model in the report.
- `P0` includes the receiver offset: a profile from one iPhone model may bias another. Profiles remain receiver-model-specific until device comparison data supports sharing.
- Verdict thresholds are untuned: false alarms cost a trip to a beacon, a missed fault costs accuracy. Both rates are reported, none is promised.
- The mobile endpoint is public by convention of the other mobile endpoints; the values are not secret, but a wrong profile degrades positioning, so writes need roles and activation.

## Migration Plan

1. Land the tool and schema (groups 1 to 5) behind no flag; nothing consumes it.
2. Land the backend resource (group 6); nothing reads it yet.
3. Land the iOS client (group 7); with no active profile the app behaves as before.
4. First real commissioning (group 9) is a separate operational step by the team; the report from it is stored outside this repository unless the team decides otherwise.
Rollback: the profile can be retired in the backend; the app falls back to defaults.

## Test Strategy

Unit tests with small fixtures (a 12 × 8 layout, 4 beacons) for window extraction, fit, bootstrap determinism, each verdict, the refusal rule and schema validation; backend integration tests (Quarkus) for the endpoints, validation and roles; Swift decoding tests; simulated end to end test `simlab generate` → `simlab commission` in CI (Linux); UJI test marked slow and skipped without `/research-data/`.

## Definition of Done

Tool, schema, backend, client and docs merged; all tests green; `openspec validate --strict` passes; simulated recovery and fault detection reported by scenario and seed; the report states origin and label; no document claims a field result; the first real walk is either done and reported by the team or recorded as an open task.

## Open Questions

1. **TEAM**: which role may activate a profile (store-manager or admin only)? The design uses the roles of `StoreReadinessResource`.
2. **TEAM**: target detection and false-alarm rates for the verdicts; set after the first simulated report.
3. **Dependency**: field names of the evidence attachment in EP-16 (`add-staged-store-readiness` is blocked on a team decision, TD-2).
4. **TEAM**: collect device comparison data before considering shared profiles across receiver models.
5. **BLOCKER (soft)**: the first real walk needs installed beacons and the pilot store; until then everything stays simulated or external.
