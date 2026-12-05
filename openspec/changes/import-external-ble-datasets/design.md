## Context

Verified state:

- `docs/engineering/research/ble-datasets.md` (2026-12-05) catalogues the datasets and their licences. Ranking and licence: `uji-ble-db` (Zenodo 1618692, DOI 10.5281/zenodo.1618692; Zenodo metadata "MIT", archive `Readme.txt`: data CC BY 4.0, scripts MIT, docs CC0, treated as CC BY 4.0), `pascacio-ble-range` (Zenodo 6463354, DOI 10.5281/zenodo.6463354, CC BY 4.0 data, MIT code, full archive 1.42 GB, only Subset A used), `uci-ibeacon-waldo` (UCI 435, DOI 10.24432/C54G80, CC BY 4.0). `uex-multislot-ble` (CC BY 4.0) and Baronti 2018 (licence unclear, not downloaded) are not in the backlog scope.
- Local copies exist in the worktree under `research-data/external/<id>/` (git-ignored by `/research-data/`, `.gitignore` line 107, verified with `git check-ignore -v`) with `SOURCE.md` files. Cloud sessions do not have them; hence a download script with checksums.
- Formats (from the local `SOURCE.md` files and `tools/sim-lab/experiments/uji_library.py::load`): UJI `data/rss/lib_rss.csv` (2100 rows by 24 beacons, value 100 = not heard), `lib_crd.csv` (x,y metres), `lib_ids.csv` (8-digit id; first digit = phone 1 to 3, third digit = campaign, `3` = 34 corridor points, `2` = 24 points of which 18 in stack aisles; decode "not verified" in the dataset notes, the experiment relies on this reading), `lib_tms.csv` (per-beacon detection timestamp), `dep/lib.csv` (beacon `id,x,y`), `obs/lib.csv` (obstacle polygon points `id,x,y,type`, type 1 = shelf). Pascacio `Processed-Data/Subset-A/Office/Config01/ReceiverDev0X/MeasurementsBLE.csv` (no header: `TestID, Timestamp(s), RSSI(dBm), Major, Minor, GT_x, GT_y`; in Subset A `GT_x` is the transmitter-receiver distance 1 to 11 m, `GT_y = 0`, Major 8, Minor = transmitter id). UCI `BLE_RSSI_dataset/iBeacon_RSSI_Labeled.csv` (header `location,date,b3001..b3013`, 1420 rows, 105 cell labels such as `O02`, `-200` = not heard, observed minimum -199) and `iBeacon_Layout.jpg`; beacon and cell coordinates exist only as a picture.
- Existing analysis code to reuse: `tools/sim-lab/experiments/uji_library.py` (`load`, `crossing`, `fit_model` truncated maximum likelihood with per-phone offsets, bootstrap over points, detection by distance and shelves crossed, positioning comparison with its own aisle zones). Output reference: `docs/engineering/research/beacon-signal/uji_library_results.json`.
- Replay consumes `measurement` lines with `source: rssi` through windowed RSSI filters and the constants -72 dBm / n 2.8 (audit 01), not through the ranging path; a dataset recording therefore exercises the RSSI path of `trilateration`, not the path used in the app.
- Recording `truth.marker` in `/2` must match `^M[0-9]{1,3}$`; `/3` adds `truth.kind` (`marker` | `continuous`) (AD-5, `extend-recording-format-provenance`).
- Audit 02 section 3.5 confirms the Lab has no `external` origin and no dataset or licence field; adding it to the format and the lab is owned by `extend-recording-format-provenance`.

## Goals / Non-Goals

Goals:
- Reproducible, safe, checksummed acquisition and conversion of exactly the in-scope datasets, with licence and citation carried into every derived file.
- A calibration report that compares the simulator's registry defaults with real data.
- A second, real-data source for the benchmark (static points) without pretending it is a walking benchmark.
- Documented mapping limits.

Non-Goals:
- Committing data or derived recordings (git hygiene, even though the licences permit redistribution with attribution).
- Making the simulator "match" a dataset automatically; defaults change only by a reviewed edit with a MODEL.md changelog entry.
- iPhone or CoreLocation realism: no dataset provides it (ble-datasets.md section 3).

## Decisions

### D1 Registry and licence table
`tools/sim-lab/datasets/registry.json` entries: `id`, `title`, `authors`, `year`, `doi`, `recordUrl`, `downloads[] {url, member?, bytes, sha256, md5?}`, `licence {id: "CC-BY-4.0", note, archiveLicenceFile, archiveLicenceFileSha256}`, `citation` (one string), `receiver` (model names as in the dataset), `beaconHardware`, `capabilities {positioning, calibration, detection}`, `verifiedIn` (path and section of `ble-datasets.md`). `simlab dataset list` prints it; `tools/sim-lab/docs/DATASETS.md` is generated from it and checked for drift (same mechanism as MODEL.md). A dataset id outside the registry is refused (`E_DATASET_NOT_IN_SCOPE`), so adding a dataset needs a reviewed registry change that cites a licence verification. UJI's `licence.note` records the Zenodo/readme discrepancy and the decision "treat as CC BY 4.0"; the licence file pin makes a changed archive visible.

### D2 Download and verification (untrusted data)
`simlab dataset fetch <id>` downloads into `research-data/external/<id>/` (created empty; refuses to write into a non-empty directory without `--resume`). Only `https` URLs on the allow-list `zenodo.org`, `archive.ics.uci.edu`; redirects to other hosts are refused; per-file size cap from the registry (expected bytes plus 1 percent). Checksums: the registry carries SHA-256 for each archive or extracted member; where Zenodo's record API publishes an MD5 the fetch compares that as well. The SHA-256 values are pinned from the first controlled download in the implementing session (trust on first use, stated in `DATASETS.md`) and compared with the Zenodo MD5 at that time; UCI publishes no checksum, so its pin is trust-on-first-use only. A mismatch deletes the partial file and exits 3. Pascacio: the 1.42 GB archive is not downloaded; the fetcher reads the zip central directory with HTTP range requests and extracts only members under `Processed-Data/Subset-A/` and `Code/Readme.txt` (licence file), verifying each member's CRC-32 from the directory and the pinned SHA-256 of a manifest of member hashes (the registry stores the member list). Extraction is zip-slip safe (normalised path must stay inside the target, no symlinks, no absolute names, member count and total size caps). Archive contents are data only: MATLAB scripts and any executable are never run; CSV parsing is by a strict reader in Python executed with `-I` in tests and CI. `simlab dataset verify <id>` recomputes hashes and the licence-file hash; `convert` and `calibrate` call it first and refuse (exit 3) on mismatch.

### D3 Conversion to recordings (AD-5, origin `external`)
Common rules: output under `research-data/converted/<id>/` (git-ignored), one JSONL recording per unit plus one `<unit>.layout.json` per dataset, written by the recording writer of `add-simulation-lab-core` (key order, number format), deterministic and byte-identical on rerun. The `session` line carries `origin: external`, `source {kind: dataset, id, doi, licence: "CC-BY-4.0", citation, url, archiveSha256, converter: "indooro-sim-lab <version>"}`, `receiver` (dataset model name), `role` (`calibration` | `evaluation` where the dataset defines campaigns), and no device or person identifier. Each unit prints the citation in the conversion report; every report or figure derived from converted data must print `source.citation` and licence (checked by tests of the report writers). Values outside -110 to -30 dBm are not written; their count per unit is reported (never dropped silently).
- UJI (`uji-ble-db`, library zone only in this change): unit = (phone, point). Fingerprints of one phone at one point become epochs at 1 s spacing in row order (original scan timing is not preserved: the per-beacon timestamps are not a reliable scan clock, noted limit), `measurement` lines `source: rssi`, beacon name `UJI<NN>`, one `truth` line of kind `marker` (label `M<point index>`, at most 58 points so the `^M[0-9]{1,3}$` rule holds) at the first epoch. Layout: `shelf` elements from obstacle rectangles of type 1, `wall` elements for the other types (pillars), beacon elements at the deployment coordinates, `gridSize` = ceil of the maximum coordinate plus 1; coordinates stay in metres. Rasterisation to 1 m cells approximates rectangles narrower than 1 m; the conversion report states for each shelf the share of its area covered by the 1 m raster and flags shelves below 0.8. Roles: campaign `3` = `calibration`, campaign `2` = `evaluation` (as in the sprint analysis. Keep the roles separate in conversion and fit all estimator inputs on calibration only).
- Pascacio (`pascacio-ble-range`, Subset A): unit = (receiver device, transmitter minor, distance). `measurement` lines `source: rssi` for each message at the dataset's timestamps. Geometry is constructed: a 14 x 4 m corridor layout, the transmitter as one beacon element at x = 0.5 m, truth at x = 0.5 + distance. Declared limits: transmitters are phones, not beacons; Android receivers; one beacon per unit; hence `capabilities.positioning = false` and the static-point benchmark refuses this dataset (`E_NO_POSITIONING`). Used for calibration (n, p1m, sigma, per-device offsets).
- UCI Waldo (`uci-ibeacon-waldo`): unit = cell label. Without the sidecar `research-data/external/uci-ibeacon-waldo/geometry.json` (format `indooro-dataset-geometry/1`: `beacons {b3001: [x, y], ...}`, `cells {O02: [x, y], ...}` in metres, written by a person from `iBeacon_Layout.jpg`) `convert` writes only `fingerprints.csv` (normalised, `-200` replaced by empty), `detection-stats.json` and exits 0 with warning `W_GEOMETRY_MISSING`. With the sidecar it writes recordings (`source: rssi`, rows in `date` order as epochs, truth marker per cell; labels must be mapped to `M<n>` by the converter's cell index; 105 cells fit the 3-digit rule). The iPhone 6S receiver is recorded in `receiver`. Cell labels are zone labels, so UCI results are reported as zone/point metrics with the stated geometric uncertainty of the transcription.

### D4 Calibration report `indooro-model-calibration/1`
`simlab dataset calibrate <id> --out DIR` writes JSON and Markdown (schema in `tools/sim-lab/datasets/schema/`), `origin: external`, with the dataset citation and licence in the first lines. Content per dataset:
- UJI: truncated maximum-likelihood fit of `p1m`, `n`, shelf loss per crossed shelf, `sigma`, per-phone offsets (library code moved from `experiments/uji_library.py::fit_model`, same results within 1e-6 on the same data), bootstrap 95 percent intervals over points, detection probability by distance bin and shelves crossed, static standard deviation by point, residual summary; comparison table "simulator default vs fitted interval" for `sigma_shadow_db` and `sigma_fast_db` (total residual `sqrt(s_shadow^2 + s_fast^2)` against the fitted `sigma`), `path_loss_n`, shelf loss (per metre model converted to per crossing with the layout's shelf depths), `loss_base` (against the detection rate for strong LOS beacons), `device_offset_db` (against the phone offsets). Each row is `inside` or `outside` the interval and never changes a default. Fit detection-rate parameters used by the estimator (including `p_det_strong` for the silent-beacon likelihood) on campaign `3` alone, and freeze them before scoring campaign `2`. The research script pooled both campaigns for `p_det_strong`, which leaked test data. Report the fit campaign and sample count and keep any pooled descriptive rates out of estimator inputs.
- Pascacio: per receiver fit of `p1m`, `n`, pooled and per-sender standard deviation, message rate per receiver, spread of `p1m` across receivers; remark that `n` of about 1 to 1.5 reflects phone transmitters and multipath and is not transferable to beacons (ble-datasets.md section 2B).
- UCI: detection rate per beacon and per cell; no path-loss fit (11 percent of cells are detections, ble-datasets.md 2C).
The report ends with "Caveats" (Android receivers, library shelving, static data, no CoreLocation). Parameter proposals are listed as text only.

### D5 Static-point benchmark mode
`simlab benchmark run --suite external-static --dataset uji-ble-db [--strategy ID ...] --out DIR` (command added by this change to the benchmark CLI of `add-positioning-benchmark-harness`, adapter and metric code reused). Per `evaluation` unit the recording is extended to a hold of `holdEpochs` (default 60) by drawing epochs with replacement from the unit's real fingerprints with a seeded stream (documented: temporal correlation of the original is lost, marginal statistics are real), so the estimators' filters can settle; the first epochs up to the benchmark warm-up are discarded and metrics use the last 10 epochs. One replay process per unit and strategy (parallel pool); if the runtime is too high a batch flag in `indooro-replay` is requested from `add-positioning-strategy-interface` (Open Questions). Metrics: error P50/P90/P95, failure rate, aisle-correct, wrong-aisle (aisle labels from the derived spatial model of the converted layout) over points; intervals by bootstrap over points; the result is `indooro-benchmark-result/1` with `origin: external`, `label` "EXTERNAL REAL DATA: <citation>, not a measurement by the Indooro team", cell identifiers `layout = uji-lib`, `scenario = static-points:<phone>`, `world = external`, and `runs[].seed` = point index (replication unit documented; if the harness schema wants an explicit unit field that is a change request to the harness before merge). Temporal metrics (jump rate, jitter, time to first fix, recovery) are `null` and marked not applicable. This result is what `external-cross-check` of the harness accepts as `present`. Estimators never see the calibration units.

### D6 Parameter flow rules
Calibration output may inform a reviewed edit of `params.py` (class `external_data`), never an automatic one; the edit cites the report path and adds a MODEL.md changelog line. Estimator defaults (`benchmark/estimator-defaults.json`) are never fitted on a unit that the static-point mode evaluates.

### D7 Tests
- No data needed (CI): fixtures under `tests/datasets/fixtures/` are tiny hand-made files that copy only the file names and column layout (not extracts of the datasets): fake `lib_rss.csv` with 3 points x 4 beacons, `obs`, `dep`, a Pascacio-like `MeasurementsBLE.csv`, a UCI-like CSV. Tests: registry schema and table drift, host allow-list, size cap, checksum mismatch, zip-slip archive and symlink member rejected (archives built in the test), range-extraction logic against a local HTTP server fixture, converter output validated against the recording-3 schema, byte-identical rerun, `-110..-30` filter counts, UCI without sidecar exits 0 with the warning and writes no recording, role split, calibration fit on synthetic data generated with known parameters (recovers them within the bootstrap interval), report prints citation and licence, `git ls-files` contains no dataset file patterns and `git check-ignore research-data/external/x` succeeds.
- Data present (marked `dataset`, skipped otherwise): `verify` passes, UJI conversion yields 58 units, calibration reproduces `uji_library_results.json` `main_fit` within the stored interval.
- No test touches the network except a manual task (3.6) that performs the real downloads once.

## Risks / Trade-offs

- Trust-on-first-use checksums protect against later tampering, not against a bad first download; the Zenodo MD5 cross-check mitigates this for two of three datasets.
- Static fingerprints and Android scans make the UJI benchmark weak evidence about walking behaviour and the iOS ranging path; every report says so and the benchmark result marks temporal metrics not applicable.
- UCI is of little use without a manual transcription; accepted, the warning is explicit and the task is tagged Mensch.
- The UJI licence discrepancy: conservative handling (attribution required) is cheap; the registry keeps both statements.
- 1 m rasterisation of library shelving may distort aisle geometry; the conversion report quantifies it.

## Migration Plan

Additive. `experiments/uji_library.py` is reduced to a wrapper that imports the library functions and keeps its CLI and output keys; its committed output is not regenerated in this change. Rollback: remove `datasets/` and the wrapper change; nothing depends on it except the optional external cross-check input of the harness.

## Test Strategy

- Linux cloud: everything under D7 "no data needed"; the manual download task needs outbound network to zenodo.org and archive.ics.uci.edu (the implementing agent may lack it; then the checksum pins stay `null` and `fetch` refuses with `E_CHECKSUM_UNPINNED` until a human pins them).
- Linux with Swift (after the harness and EP-05): the static-point run on UJI data.
- macOS/Xcode and devices: not needed.

## Definition of Done

- `simlab dataset list|fetch|verify|convert|calibrate` work for the three datasets as specified; tests without data green in CI; data tests green locally.
- `docs/DATASETS.md` lists licence, citation, size, checksum and mapping limits for each dataset.
- Calibration report for UJI reproduces the sprint figures; the Markdown contains the citation and the comparison table.
- Static-point run on UJI produces a schema-valid `external` result with the replay binary.
- `npx -y @fission-ai/openspec@1.3.1 validate import-external-ble-datasets --strict` passes.

## Open Questions

- Real SHA-256 and MD5 values are unknown until the first download (no network was available when this change was written); not a blocker for the design, but `fetch` must stay disabled for an unpinned dataset.
- Does `add-positioning-benchmark-harness` want an explicit replication-unit field in `indooro-benchmark-result/1`? Decide before that change merges (non-blocking: `seed` = point index works).
- Is per-process replay of about 58 units x strategies fast enough? If not, a batch flag in `indooro-replay` (owner `add-positioning-strategy-interface`).
- Do the team want UCI Waldo geometry transcribed (Mensch)? Without it only detection statistics are delivered.
- UEx multi-slot (CC BY 4.0, beacon coordinates, three phones per deployment) would be the next candidate; a separate change.
