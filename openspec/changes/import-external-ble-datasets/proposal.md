## Why

No real beacon recording exists in the repository and none can be produced before the field day (FACTS: "All accuracy numbers so far are synthetic"). A simulator calibrated and judged only against itself is circular (AD-6). Public BLE datasets are the only real RSSI available now. `docs/engineering/research/ble-datasets.md` catalogues them and the sprint analysis `tools/sim-lab/experiments/uji_library.py` (output `docs/engineering/research/beacon-signal/uji_library_results.json`) already extracted useful facts from the UJI library set: path-loss exponent about 2.6, residual sigma 6.1 to 6.5 dB, shelf loss about 1 dB per crossed shelf (95 percent interval 0.9 to 1.4), phone offsets of about 17 to 19 dB between models, static standard deviation median 3.8 dB, and a detection rate of only 66 percent for strong line-of-sight beacons below 3 m. That analysis is a one-off script with hard-coded paths; the data cannot be re-fetched, the result is not in the shared recording format, and the real Swift estimators cannot run on it.

The datasets also have hard limits that the program must not paper over: no iPhone with beacon hardware and ground truth (only UCI 435 uses an iPhone 6S, with grid-cell labels and no machine-readable coordinates), no supermarket, Android scans instead of CoreLocation ranging, static fingerprints without walking truth, and one dataset (UJI) whose Zenodo metadata says MIT while the archive readme says CC BY 4.0.

## What Changes

- Dataset registry `tools/sim-lab/datasets/registry.json` and generated table `tools/sim-lab/docs/DATASETS.md`: per dataset DOI, URL, size, SHA-256 (and Zenodo MD5 where published), licence, licence-file pin, citation, receiver, capabilities. Scope: exactly the datasets whose licence is recorded in `ble-datasets.md`: `uji-ble-db`, `pascacio-ble-range` (Subset A), `uci-ibeacon-waldo`. Others are refused.
- CLI `simlab dataset fetch|verify|convert|calibrate|list`: download by script into the git-ignored `research-data/external/<id>/` with host allow-list, size cap, checksum verification and archive-safety checks; nothing is committed, nothing from an archive is executed.
- Converters to `indooro-recording/3` with `origin: external` and the dataset citation and licence in `source`: UJI library (static fingerprints, shelves, beacons, calibration/evaluation roles by campaign), Pascacio Subset A (constructed one-dimensional geometry, calibration only), UCI Waldo (requires a human-transcribed geometry sidecar; without it only detection statistics are produced).
- Calibration report `indooro-model-calibration/1`: fitted parameters with bootstrap intervals, device offsets, detection model, residuals, and a comparison with the simulator's registry defaults; no default is changed automatically.
- Static-point benchmark mode (`simlab benchmark run --suite external-static`): runs the real Swift strategies on UJI evaluation points and writes an `indooro-benchmark-result/1` with origin `external`, the second source for the anti-circularity rules of `add-positioning-benchmark-harness`.
- Tests that need no data (format-mimicking hand-made fixtures) plus data-dependent tests that run only when the data is present locally.

## Capabilities

### New Capabilities
- `external-ble-datasets`: registry and licence handling, safe download and verification, converters with provenance, calibration report, static-point benchmark mode, mapping limits.

### Modified Capabilities
- none.

## Impact

- New: `tools/sim-lab/indooro_sim/datasets/*`, `tools/sim-lab/datasets/registry.json`, `tools/sim-lab/docs/DATASETS.md`, tests and fixtures under `tools/sim-lab/tests/datasets/`; `tools/sim-lab/experiments/uji_library.py` becomes a thin wrapper around the library code (output keys kept and detection-rate fitting corrected). `.gitignore` already contains `/research-data/`; this change adds a test that it stays ignored.
- Needs `add-simulation-lab-core` (package, parameter registry, recording writer) and `extend-recording-format-provenance` (schema with `origin: external` and `source`) to start. The static-point mode additionally needs `add-positioning-benchmark-harness` (result schema, runner) and `add-positioning-strategy-interface` (`indooro-replay`). The Python converters and calibration are cloud class 1; the replay part is class 2 after those changes.
- Out of scope: other datasets (UEx multi-slot is licensed CC BY 4.0 but outside the backlog scope; Baronti 2018 has an unclear licence and is excluded), committing any dataset or derived data, real field recordings, changing simulator defaults (a separate reviewed edit), supermarket claims.
- Coordination: `define-spatial-store-model` Python runner and `add-simulation-lab-core` also touch `tools/sim-lab/indooro_sim/`; new code is confined to the subpackage `datasets/` and the existing experiment wrapper. The benchmark result schema is owned by `add-positioning-benchmark-harness`.
- Team need (Mensch): transcribing UCI Waldo beacon and cell coordinates from `iBeacon_Layout.jpg` if UCI positioning is wanted.
