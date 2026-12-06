# External BLE datasets: what they can and cannot show

All data in this document is **EXTERNAL**: recorded by third parties and published under CC BY 4.0. It is never shown as a
measurement by the Indooro team (`origin: measured` is reserved for recordings of the iOS app). Licence, citation, size and
checksum status per dataset: [`DATASETS.md`](DATASETS.md) (generated from `datasets/registry.json`).

| | `uji-ble-db` | `pascacio-ble-range` (Subset A) | `uci-ibeacon-waldo` |
|---|---|---|---|
| Receiver | three Android phones | six Android phones | iPhone 6S |
| Transmitters | Accent Systems iBKS105 beacons | phones advertising iBeacon frames | 13 iBeacons |
| Motion | static fingerprints | static, 90 s per distance | static, grid cells |
| Source type | `rssi` | `rssi` | `rssi` |
| Ground truth | coordinates | distance | cell labels (zones) |
| Good for | path loss with shelves, detection, noise, phone offsets, static positioning | path loss and noise per receiver | detection rates; fingerprints |
| Not good for | walking, iOS ranging path, supermarket metal shelving | beacon path loss (phone transmitters), positioning | path loss, coordinates without the geometry sidecar |

No dataset provides iOS CoreLocation output (`rssi` here is a raw scan value, never `ranging`), a supermarket, or walking.

## Commands (from the repository root, `simlab` installed as in the README)

```bash
simlab dataset list [--format json|markdown]
simlab dataset fetch <id>                 # research-data/external/<id>/, needs pinned checksums
simlab dataset verify <id>
simlab dataset convert <id> [--out DIR]   # default research-data/converted/<id>/
simlab dataset calibrate <id> --out DIR   # needs scipy (extra `proto`)
```

* **Fetch.** Only `https` on `zenodo.org` and `archive.ics.uci.edu`, redirects to other hosts are refused, size cap, SHA-256
  (and Zenodo MD5), zip-slip safe extraction. Pascacio is read by HTTP Range requests (only `Processed-Data/Subset-A/` and
  `Code/Readme.txt`); the 1.42 GB archive is not downloaded. Archive contents are data only: nothing is executed or imported.
  While the registry pins are `null` fetch refuses (`E_CHECKSUM_UNPINNED`); a human runs `fetch --first-download`, compares
  with the MD5 on the Zenodo record API, and enters the printed pins in a reviewed registry change. Checksums are trust on
  first use.
* **Verify** is run by `convert` and `calibrate` first (exit 3 on a mismatch or a changed licence file). `--allow-unpinned`
  uses data without pins and warns.
* **Convert** writes `indooro-recording/3` with `origin: external`, `source` (dataset id, DOI, licence, citation, URL, archive
  SHA-256, converter), `receiver`, role (UJI: campaign 3 = `calibration`, campaign 2 = `evaluation`), and `truth` markers.
  Values outside -110..-30 dBm are not written and are counted per unit in `conversion-report.json/.md`.
  UCI without `geometry.json` (`indooro-dataset-geometry/1`, transcribed by a person from `iBeacon_Layout.jpg`) writes only
  `fingerprints.csv` and `detection-stats.json` and prints `W_GEOMETRY_MISSING`.
* **Calibrate** writes `indooro-model-calibration/1` (JSON and Markdown): fitted parameters with 95 % bootstrap intervals over
  points and a table "simulator default versus fitted interval" (`inside` or `outside`). It never changes `params.py` or
  `MODEL.md`; a change is a separate reviewed edit citing the report.

## Mapping limits to keep in mind

* UJI: epochs are spaced 1 s in row order (original scan timing is not preserved); the phone and campaign decoding of the
  8-digit id is not verified by the dataset notes; shelves are rasterised to 1 m cells (the conversion report gives the
  raster share per shelf and flags those below 0.8).
* Pascacio: the corridor geometry is constructed; the exponent n of about 1 to 1.5 belongs to phone transmitters and does not
  transfer to beacons; units are grouped by (receiver, transmitter, distance) because the TestID encoding is not decoded.
* UCI: only about 11 % of the beacon-cell values are detections; cell coordinates carry the uncertainty of the hand transcription.

## Leakage rule

Everything fitted for comparison with the simulator, and every detection-rate parameter an estimator may use
(`p_det_strong`), is fitted on UJI campaign 3 only. Campaign 2 units are evaluation points and never an input of a fitted
number. Pooled descriptive statistics are labelled `descriptive` and are not estimator inputs. Estimator defaults are never
fitted on a unit that a benchmark evaluates.

## How to cite

Every report or figure derived from converted data prints `source.citation` and the licence. Use the citation strings of
`DATASETS.md` unchanged and state: "external data, not a measurement by the Indooro team".

## Static-point benchmark

`simlab benchmark run --suite external-static` (design D5) depends on `add-positioning-benchmark-harness`, which is not merged
yet; it is not implemented in this change (tasks 5.x).
