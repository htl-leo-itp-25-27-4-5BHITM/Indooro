## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` is merged: `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab describe params --format json | head -c 200`.
- [x] 0.2 Confirm `extend-recording-format-provenance` is merged: `ls recording/schema/indooro-recording-3.schema.json` and read its `origin`, `source`, `receiver`, `truth.kind` definitions; adapt field names in design D3 if they differ.
- [x] 0.3 For the static-point part (section 5 only): confirm `add-positioning-benchmark-harness` and `add-positioning-strategy-interface` are merged (`simlab benchmark --help` lists `run`; `indooro-replay --help` works). Sections 1 to 4 do not need them.
- [x] 0.4 Record the starting state: `git log -1 --format=%H`, `git check-ignore -v research-data/external/x` (expected: matches `/research-data/`), `ls research-data/external 2>&1`, outbound network check `curl -sI https://zenodo.org | head -1` (note the result; without network the pins in 1.4 stay null).
- [x] 0.5 Create branch `eng/import-external-ble-datasets`; run `npx -y @fission-ai/openspec@1.3.1 validate import-external-ble-datasets --strict`.

## 1. Registry, licence table, git hygiene

- [x] 1.1 Write `tests/datasets/test_git_hygiene.py` (no tracked dataset patterns, `git check-ignore` succeeds, no file below `research-data/` tracked) and `tests/datasets/test_registry.py` (schema of `registry.json`, scope list is exactly the three ids, every entry cites `ble-datasets.md`, unknown id exits 2); expect failures.
- [x] 1.2 Create `tools/sim-lab/datasets/registry.json` and its JSON Schema with the three entries; fill DOI, URLs, licences and notes from `docs/engineering/research/ble-datasets.md` (UJI note records Zenodo "MIT" versus archive CC BY 4.0), citation strings, receivers, capability flags; leave `sha256` null until 1.4.
- [x] 1.3 Implement `indooro_sim/datasets/registry.py` and `simlab dataset list [--format json|markdown]`; generate `tools/sim-lab/docs/DATASETS.md` (licence table, citation, mapping limits per dataset, "checksums are trust-on-first-use" note) with a drift test.
- [ ] 1.4 (Mensch or network session) Download each dataset once with the fetcher of section 2, compute SHA-256, compare with the MD5 from `https://zenodo.org/api/records/<id>` (`files[].checksum`) for UJI and Pascacio, write the pins into `registry.json` (member manifest hash for Pascacio, licence-file hashes for all three), commit. If no network is available, leave the pins null and record that `fetch` is blocked with `E_CHECKSUM_UNPINNED`.

## 2. Fetch and verify

- [x] 2.1 Write tests with a local `http.server` fixture (range support, redirect to a foreign host, oversized body, wrong checksum) and archive fixtures built in the test (zip-slip, symlink member, member-count and size caps); expect failures.
- [x] 2.2 Implement `indooro_sim/datasets/fetch.py`: host allow-list, redirect check, size cap, streaming SHA-256 and MD5, resume rules, target directory creation (refuse non-empty without `--resume`), exit codes 2/3, `E_CHECKSUM_UNPINNED`.
- [x] 2.3 Implement the safe extractor (`indooro_sim/datasets/extract.py`) and the Pascacio range reader (zip central directory via HTTP Range, extract only `Processed-Data/Subset-A/` and `Code/Readme.txt`, CRC-32 check, member-manifest hash).
- [x] 2.4 Implement `simlab dataset verify <id>` and the pre-check used by `convert` and `calibrate` (checksums plus licence-file hash); test the changed-licence-file case.
- [ ] 2.5 (Gerät/Netz: any session with network) Run `simlab dataset fetch uji-ble-db`, `uci-ibeacon-waldo`, `pascacio-ble-range` once; run `verify`; note sizes and runtimes in the PR description; do not commit the data.

## 3. Converters

- [x] 3.1 Add hand-made fixtures under `tests/datasets/fixtures/` (UJI-like, Pascacio-like, UCI-like, plus a UCI geometry sidecar) that copy only file names and columns; add `tests/datasets/test_convert_*.py` for the scenarios of the spec (12 epochs per unit, only detected beacons, out-of-range counted, determinism, schema validity, UCI warning without sidecar, Pascacio constructed geometry); expect failures.
- [x] 3.2 Implement `indooro_sim/datasets/adapters/uji.py` (D3): decode phone and campaign from `lib_ids`, group fingerprints to units, epochs at 1 s, `source: rssi`, markers `M<n>`, layout from `obs`/`dep` (type 1 shelf, others wall, beacons `UJI<NN>`), roles by campaign, rasterisation fidelity report per shelf; verify the id decoding against the real data in 3.6.
- [x] 3.3 Implement `adapters/pascacio.py` (processed `MeasurementsBLE.csv`, units by `TestID` decoding documented in `Code/bleformat.m` read as text only, constructed corridor layout) and `adapters/uci.py` (labeled CSV, `-200` handling, `-110..-30` filter, `fingerprints.csv`, `detection-stats.json`, sidecar format `indooro-dataset-geometry/1` with schema, recordings when the sidecar exists).
- [x] 3.4 Implement the shared writer glue `indooro_sim/datasets/convert.py` (session line with `origin: external`, `source`, `receiver`, `role`; conversion report with counts, citation and licence; `simlab dataset convert <id> [--out DIR]`).
- [x] 3.5 Add the report-writer test that every Markdown/JSON produced from converted data contains `source.citation` and the licence identifier.
- [ ] 3.6 (Lokal or network session) With the real data present: run `simlab dataset convert uji-ble-db`, confirm 58 units (24 + 34 points times phones), check the id decoding against `Readme.txt` in the archive, confirm all recordings validate against the schema, and note unit counts and rasterisation fidelity in the PR.
- [ ] 3.7 (Mensch: team, optional) Transcribe beacon and cell coordinates of UCI Waldo from `iBeacon_Layout.jpg` into `research-data/external/uci-ibeacon-waldo/geometry.json`; then run `convert` again. Not required for merging this change.

## 4. Calibration report

- [x] 4.1 Move `load`, `crossing` and `fit_model` from `experiments/uji_library.py` into `indooro_sim/datasets/calibrate.py` (extra `proto`/`experiments` for scipy); keep the experiment CLI and output keys; `tests/datasets/test_calibrate.py`: recovery of known parameters on simulator-generated static data (interval contains truth), and a `dataset`-marked test that the real UJI fit equals `uji_library_results.json` `main_fit` within 1e-6 point estimates.
- [x] 4.2 Implement detection-by-distance/shelves, static standard deviation and the comparison table "simulator default vs fitted interval" (D4) including the shelf-per-metre to shelf-per-crossing conversion (document the formula in the report). Fit estimator detection rates on calibration campaign `3` only. Test that changing only evaluation detections cannot change fitted detection parameters, and record fit provenance in conversion and calibration reports.
- [x] 4.3 Implement Pascacio (per-receiver fit, per-sender std, message rate, spread of `p1m`) and UCI (detection rates) report sections; add `schema/indooro-model-calibration-1.schema.json` plus valid/invalid samples.
- [x] 4.4 Implement `simlab dataset calibrate <id> --out DIR` writing JSON and Markdown; test that `git status` of `params.py` and `MODEL.md` is unchanged after a run.
- [ ] 4.5 (Lokal or network session) Run the three calibration reports on the real data; paste the UJI comparison table into the PR description and list the rows marked `outside` as input for a separate reviewed parameter edit.

## 5. Static-point benchmark mode (needs section 0.3)

- [x] 5.1 Implement `indooro_sim/datasets/static_points.py` (hold construction by seeded resampling, evaluation units only, last-10-epoch metrics, null temporal metrics, bootstrap over points) reusing `indooro_sim.bench.replay_adapter` and `bench.metrics`; tests with the stub replay binary of the harness.
- [x] 5.2 Add the `external-static` suite to `simlab benchmark run` (dataset option, `E_NO_POSITIONING` for Pascacio), write the result with `origin: external` and label, validate against the harness result schema; if a replication-unit field is needed, raise it with the owner of `add-positioning-benchmark-harness` and record the decision in `design.md`.
- [ ] 5.3 (Lokal or Linux with Swift) Run the mode on the converted UJI evaluation units with the real `indooro-replay`, record runtime per unit and strategy, and the resulting table in the PR; if runtime exceeds 20 minutes for 24 units x strategies, open a request for a batch flag.

## 6. Documentation

- [x] 6.1 Write `tools/sim-lab/docs/EXTERNAL_DATA.md`: what each dataset can and cannot show (receiver, hardware, static/walking, source type, label type), how to fetch, verify, convert, calibrate, how to cite, the leakage rule, and the statement that external results are never shown as measured by the Indooro team.
- [x] 6.2 Update `tools/sim-lab/README.md` with the dataset commands; update the docstring of `experiments/uji_library.py` to point to the library code.

## 7. Verification and hand-over

- [x] 7.1 Run `pytest tools/sim-lab/tests/datasets -q` without `research-data/` (dataset tests skipped) and, locally with data, with `-m dataset`.
- [ ] 7.2 (Mensch: offen beim Abschluss) Run `simlab dataset list`, `verify` for all three datasets and one full `convert` + `calibrate` cycle for UJI; confirm `git status` shows no dataset or converted file.
- [x] 7.3 Run `npx -y @fission-ai/openspec@1.3.1 validate import-external-ble-datasets --strict` and `validate --all --strict`.
- [x] 7.4 Tick finished checkboxes; write the PR status note (pins set or blocked, units converted, calibration comparison table, static-point status, open questions); small logical commits pushed often on branch `eng/import-external-ble-datasets`. — erledigt durch Merge (Abschluss 2026-12-07)
