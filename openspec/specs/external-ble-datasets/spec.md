# external-ble-datasets Specification

## Purpose
Research tooling in `tools/sim-lab/indooro_sim/datasets` (`simlab dataset`): registry, fetch, verify, convert and calibrate commands for three public BLE datasets (UJI, Pascacio, UCI Waldo), and a static-point benchmark mode. Only the tool exists: the registry checksum pins are unset, so `fetch` refuses, and no download, conversion, calibration or benchmark run on real dataset files has been made. Datasets are never committed.
## Requirements
### Requirement: Only datasets with a recorded licence are in scope
The registry `tools/sim-lab/datasets/registry.json` SHALL list exactly the datasets `uji-ble-db`, `pascacio-ble-range` (Subset A) and `uci-ibeacon-waldo`, each with DOI, URL, size, licence identifier, a note on any licence discrepancy, citation, receiver and a reference to the section of `docs/engineering/research/ble-datasets.md` in which the licence was verified. Every `simlab dataset` command SHALL refuse an id that is not in the registry with exit code 2 and `E_DATASET_NOT_IN_SCOPE`. `tools/sim-lab/docs/DATASETS.md` SHALL be generated from the registry and a test SHALL fail when they differ.

#### Scenario: Dataset with unclear licence
- **WHEN** `simlab dataset fetch baronti-2018` runs
- **THEN** it exits with code 2 and prints `E_DATASET_NOT_IN_SCOPE`

#### Scenario: Licence discrepancy visible
- **WHEN** `simlab dataset list --format json` runs
- **THEN** the entry `uji-ble-db` has licence `CC-BY-4.0` and a non-empty note naming the Zenodo metadata value "MIT"

#### Scenario: Table drift
- **GIVEN** a registry edit without regenerating `DATASETS.md`
- **WHEN** `tests/datasets/test_registry_doc.py` runs
- **THEN** it fails

### Requirement: Datasets are downloaded by script, never committed
`simlab dataset fetch <id>` SHALL be the only supported way to obtain data, SHALL write into `research-data/external/<id>/`, and the repository SHALL NOT contain any dataset file or derived recording: a test SHALL fail when `git ls-files` lists a path matching `*.zip`, `lib_rss.csv`, `MeasurementsBLE.csv`, `iBeacon_RSSI_*.csv` or any path below `research-data/`, and SHALL fail when `git check-ignore research-data/external/x` does not succeed. Tests that need dataset content SHALL use hand-made fixtures that copy only file names and column layout.

#### Scenario: Ignored directory
- **WHEN** the git hygiene test runs
- **THEN** `research-data/external/uji-ble-db/data/rss/lib_rss.csv` is reported as ignored

#### Scenario: Tracked dataset file
- **GIVEN** a file named `lib_rss.csv` added to the index
- **WHEN** the git hygiene test runs
- **THEN** it fails and names the file

### Requirement: Downloads are restricted, verified and safe to extract
`fetch` SHALL use only `https` URLs whose host is `zenodo.org` or `archive.ics.uci.edu` and SHALL refuse redirects to other hosts; SHALL abort a download that exceeds the registry's expected size by more than 1 percent; SHALL verify the SHA-256 of every downloaded archive or extracted member against the registry and, where the registry holds one, the MD5 published by Zenodo; SHALL refuse with `E_CHECKSUM_UNPINNED` when the registry has no pinned checksum; SHALL delete the partial file and exit with code 3 on a mismatch; SHALL extract archives only below the target directory, rejecting absolute names, `..` segments, symbolic links and archives exceeding the member-count or total-size caps; and SHALL NOT execute or import any file contained in an archive.

> **Status 2026-12-12 — NOT MET:** every checksum pin in `tools/sim-lab/datasets/registry.json` (archive SHA-256, MD5, content manifest, licence file) is null, so `fetch` and `verify` refuse with `E_CHECKSUM_UNPINNED` (`indooro_sim/datasets/fetch.py`); no dataset has been downloaded. Tracked: none (human tasks 1.4 and 2.5 of the archived change `import-external-ble-datasets`).

#### Scenario: Checksum mismatch
- **GIVEN** a downloaded file whose SHA-256 differs from the registry
- **WHEN** `fetch` verifies it
- **THEN** the file is deleted, nothing is extracted and the exit code is 3

#### Scenario: Zip slip
- **GIVEN** a test archive containing the member `../../evil.csv`
- **WHEN** it is extracted
- **THEN** extraction is refused with exit code 3 and no file is created outside the target directory

#### Scenario: Foreign host
- **GIVEN** a redirect to `http://example.org/data.zip`
- **WHEN** `fetch` follows redirects
- **THEN** it aborts with exit code 3 and does not request the foreign URL

#### Scenario: Partial Pascacio extraction
- **GIVEN** a local HTTP server serving a zip file with range support
- **WHEN** the Pascacio fetcher runs
- **THEN** only members below `Processed-Data/Subset-A/` and the licence file are written and each member's CRC-32 matches the zip directory

### Requirement: Verification gates conversion and calibration
`simlab dataset verify <id>` SHALL recompute all checksums and the hash of the archive's licence file against the registry pin. `convert` and `calibrate` SHALL run the verification first and refuse with exit code 3 when it fails, including when the licence file changed.

> **Status 2026-12-12 — NOT MET:** with unset registry pins `verify` cannot pass, so `convert` and `calibrate` cannot run on real data; behaviour is tested with fixtures only. Tracked: none.

#### Scenario: Changed licence file
- **GIVEN** a local dataset directory whose licence file differs from the pinned hash
- **WHEN** `simlab dataset convert uji-ble-db` runs
- **THEN** it exits with code 3 and states that the licence file changed

### Requirement: Converters write indooro-recording/3 with origin external, citation and licence
Every converted recording SHALL validate against `recording/schema/indooro-recording-3.schema.json`, SHALL have `session.origin = "external"`, a `source` carrying the dataset id, DOI, licence identifier, citation, URL, archive SHA-256 and the converter version, the dataset's receiver model in `receiver`, and `truth` lines of kind `marker`; SHALL contain no device or person identifier; and SHALL be byte-identical on a rerun. Measurement values outside -110 to -30 dBm SHALL NOT be written and SHALL be counted per unit in the conversion report. Every report or figure produced from converted data SHALL print the citation and the licence.

> **Status 2026-12-12 — UNVERIFIED:** converters (`tools/sim-lab/indooro_sim/datasets/adapters`) are tested with hand-made fixtures; no conversion of real UJI, Pascacio or UCI files has been run, and the 58-unit count for UJI is unchecked. Tracked: none.

#### Scenario: UJI unit
- **GIVEN** fixture data with one point, two phones and 12 fingerprints per phone
- **WHEN** `simlab dataset convert uji-ble-db` runs
- **THEN** two recordings are written, each with 12 epochs spaced 1 s apart, `source: rssi` measurement lines for the detected beacons only, one `marker` truth line, `origin: external` and the UJI citation

#### Scenario: Out-of-range values counted
- **GIVEN** a UCI-like fixture row with the value -199 for one beacon
- **WHEN** the converter runs
- **THEN** no measurement line is written for that value and the conversion report lists one rejected value for that unit

#### Scenario: Determinism
- **WHEN** the same conversion runs twice
- **THEN** all output files are byte-identical

### Requirement: Mapping limits are enforced and documented per dataset
`DATASETS.md` and the conversion report SHALL state for each dataset: receiver type (Android or iPhone), beacon hardware or phone transmitters, static or walking, source type (`rssi`, never `ranging`), whether ground truth is coordinates or labels, and the capability flags `positioning`, `calibration`, `detection`. The converter for `pascacio-ble-range` SHALL use a constructed one-dimensional geometry and the static-point benchmark SHALL refuse it with `E_NO_POSITIONING`. The converter for `uci-ibeacon-waldo` SHALL write recordings only when the geometry sidecar `geometry.json` (`indooro-dataset-geometry/1`) exists; otherwise it SHALL write only `fingerprints.csv` and `detection-stats.json`, exit with code 0 and print `W_GEOMETRY_MISSING`.

#### Scenario: UCI without geometry
- **GIVEN** the UCI data without a sidecar
- **WHEN** `simlab dataset convert uci-ibeacon-waldo` runs
- **THEN** exit code 0, the warning `W_GEOMETRY_MISSING` is printed and no `.jsonl` recording is written

#### Scenario: Pascacio is not a positioning dataset
- **WHEN** `simlab benchmark run --suite external-static --dataset pascacio-ble-range` runs
- **THEN** it exits with code 2 and prints `E_NO_POSITIONING`

### Requirement: Calibration and evaluation units are separated
The UJI converter SHALL assign the role `calibration` to campaign 3 units and `evaluation` to campaign 2 units. The calibration report SHALL use only `calibration` units for fitted parameters that are compared with simulator defaults, and the static-point benchmark SHALL use only `evaluation` units. A parameter fitted on a unit SHALL NOT be used to evaluate that same unit. Any detection-rate parameter used to score an evaluation campaign SHALL be fitted only on its calibration campaign. The conversion and calibration reports SHALL identify the fit campaign and keep pooled descriptive rates out of estimator inputs.

#### Scenario: Leakage guard
- **WHEN** the static-point benchmark loads the unit list
- **THEN** it contains no unit with role `calibration`

### Requirement: The calibration report compares the simulator with real data and never changes it
`simlab dataset calibrate <id>` SHALL write `indooro-model-calibration/1` JSON and Markdown with `origin: external`, the citation, the licence and the caveats (receiver type, environment, static data). For UJI it SHALL contain the fitted `p1m`, `n`, shelf loss per crossed shelf, `sigma` and per-phone offsets with 95 percent bootstrap intervals over points, the detection probability by distance bin and shelves crossed, the static standard deviation by point, and a table comparing each simulator registry default with the fitted interval marked `inside` or `outside`. On data generated by the simulator itself with known parameters, the fit SHALL recover them within its interval. No command SHALL modify `params.py` or `docs/MODEL.md`.

> **Status 2026-12-12 — UNVERIFIED:** `simlab dataset calibrate` has never run on real data, so no `indooro-model-calibration/1` report from real data exists. The committed UJI figures in `docs/engineering/research/beacon-signal/uji_library_results.json` come from the separate script `tools/sim-lab/experiments/uji_library.py`, not from this command. Tracked: none.

#### Scenario: Known-parameter recovery
- **GIVEN** a synthetic static dataset generated with `n = 2.4`, `sigma = 6` and no shelves
- **WHEN** the fit runs
- **THEN** the interval for `n` contains 2.4 and the interval for `sigma` contains 6

#### Scenario: Comparison table
- **WHEN** the UJI report is generated from the local dataset
- **THEN** it contains one row for each of `path_loss_n`, shelf loss, total residual sigma, `loss_base` and `device_offset_db` with the simulator default and the verdict `inside` or `outside`

#### Scenario: Defaults untouched
- **WHEN** `simlab dataset calibrate uji-ble-db` finishes
- **THEN** `git status --porcelain tools/sim-lab/indooro_sim/params.py tools/sim-lab/docs/MODEL.md` is empty

### Requirement: A static-point benchmark mode runs the real strategies on external evaluation points
`simlab benchmark run --suite external-static --dataset uji-ble-db` SHALL convert each `evaluation` unit to a hold of 60 epochs by seeded resampling with replacement from the unit's real fingerprints, SHALL run every selected strategy through `indooro-replay` with truth stripped, SHALL compute error P50, P90, P95, failure rate, aisle-correct and wrong-aisle on the last 10 epochs of each point with the metric definitions of `positioning-benchmark`, SHALL set the temporal metrics (jump rate, standing jitter, time to first fix, recovery time) to null, and SHALL write an `indooro-benchmark-result/1` with `origin: external`, the dataset citation in `label` and bootstrap intervals over points. The result SHALL NOT be merged with simulated results.

> **Status 2026-12-12 — UNVERIFIED:** the `external-static` suite has not run on converted UJI units with the real `indooro-replay` (tasks 5.3 and 7.2 of the archived change are open); the benchmark audit therefore reports the external cross-check as missing. Tracked: none.

#### Scenario: Result labelling
- **WHEN** the run completes
- **THEN** the result has `origin: external`, `label` containing the UJI citation and the text "not a measurement by the Indooro team", and every cell has `n` equal to the number of evaluation points

#### Scenario: Truth stripped
- **WHEN** the replay stub records the input lines
- **THEN** it saw zero `truth` lines

#### Scenario: Temporal metrics not applicable
- **WHEN** the result is read
- **THEN** `jumpRate`, `standingJitter`, `timeToFirstFix` and `recoveryTime` are null for every run

### Requirement: Tests run without network and without dataset content
The test suite SHALL pass on a clean Linux runner without network access and without any file below `research-data/`. Tests that need real dataset files SHALL be marked `dataset` and SHALL be skipped when the files are absent. No test SHALL contact an external host.

#### Scenario: CI without data
- **GIVEN** a runner without `research-data/`
- **WHEN** `pytest tools/sim-lab/tests/datasets` runs
- **THEN** all non-`dataset` tests pass and the `dataset` tests are reported as skipped

