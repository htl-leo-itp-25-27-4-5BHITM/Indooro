# External BLE datasets (generated)

Generated from `tools/sim-lab/datasets/registry.json` by `simlab dataset list --format markdown`. Do not edit by hand.

All data listed here is **EXTERNAL**: recorded by third parties, never a measurement by the Indooro team. Datasets are
downloaded by `simlab dataset fetch` into `research-data/external/<id>/` (git-ignored) and are never committed. Every report
and figure derived from them must print the citation and the licence.

Checksums are trust-on-first-use: the SHA-256 pins come from the first controlled download (cross-checked with the MD5 that
Zenodo publishes where one exists; UCI publishes none). They detect later changes, not a bad first download.

## Licence table

| id | licence | size | DOI | checksums | licence verified in |
|---|---|---|---|---|---|
| `uji-ble-db` | CC-BY-4.0 | 451 KB | 10.5281/zenodo.1618692 | not pinned (fetch blocked: `E_CHECKSUM_UNPINNED`) | docs/engineering/research/ble-datasets.md, section 2A (UJI BLE Library/Geotec) |
| `pascacio-ble-range` | CC-BY-4.0 | 1.42 GB | 10.5281/zenodo.6463354 | not pinned (fetch blocked: `E_CHECKSUM_UNPINNED`) | docs/engineering/research/ble-datasets.md, section 2B (Pascacio et al.) |
| `uci-ibeacon-waldo` | CC-BY-4.0 | 148 KB | 10.24432/C54G80 | not pinned (fetch blocked: `E_CHECKSUM_UNPINNED`) | docs/engineering/research/ble-datasets.md, section 2C (UCI BLE RSSI) |

## `uji-ble-db`

- Title: BLE RSS measurements database and supporting materials (UJI library, Universitat Jaume I)
- Authors: G. M. Mendoza-Silva, M. Matey-Sanz, J. Torres-Sospedra, J. Huerta (2018)
- Citation: Mendoza-Silva, G. M., Matey-Sanz, M., Torres-Sospedra, J., Huerta, J. (2018). BLE RSS measurements database and supporting materials. Zenodo, DOI 10.5281/zenodo.1618692. Paper: Data 4(1):12 (2019). CC BY 4.0.
- Record: https://zenodo.org/records/1618692
- Licence: CC-BY-4.0. Zenodo record metadata says "MIT"; the archive Readme.txt says data CC BY 4.0, scripts MIT, documentation CC0. The two statements disagree, so the data is treated conservatively as CC BY 4.0 (attribution required). The licence file pin makes a changed archive visible.
- Receiver: Galaxy A5 (2017), bq Aquaris X5 Plus, Galaxy S6 (library zone; Android)
- Transmitters: Accent Systems iBKS105, -12 dBm in the library
- Environment: university library between book stacks (shelf and pillar polygons)
- Motion: static fingerprints at surveyed points
- Ground truth: coordinates (m)
- Source type in recordings: `rssi` (never `ranging`)
- Capabilities: positioning=yes, calibration=yes, detection=yes
- Mapping limits:
  - Android receivers, no iPhone; static fingerprints, not a walk
  - per-beacon timestamps are not a reliable scan clock, so epochs are spaced 1 s in row order
  - decoding of the 8-digit fingerprint id (phone, campaign) is not verified by the dataset notes
  - obstacle polygons are rasterised to 1 m cells; narrow shelves are approximated (fidelity report per shelf)

## `pascacio-ble-range`

- Title: Mobile device-based Bluetooth Low Energy Database for range estimation in indoor environments (Subset A)
- Authors: P. Pascacio, J. Torres-Sospedra, A. R. Jimenez, S. Casteleyn (2022)
- Citation: Pascacio, P., Torres-Sospedra, J., Jimenez, A. R., Casteleyn, S. Mobile device-based Bluetooth Low Energy Database for range estimation in indoor environments. Sci. Data 9:281 (2022), DOI 10.1038/s41597-022-01406-2. Data: Zenodo DOI 10.5281/zenodo.6463354. CC BY 4.0.
- Record: https://zenodo.org/records/6463354
- Licence: CC-BY-4.0. Data CC BY 4.0, code MIT (ble-datasets.md section 2B). Only Subset A and the readme are fetched; the 1.42 GB archive is never downloaded in full.
- Receiver: six Android phones (Galaxy S8, Lenovo Yoga Book, Galaxy A7 Duos, Galaxy S6, Honor 20 Lite, Galaxy A5)
- Transmitters: none: the transmitters are phones advertising iBeacon frames at 10 Hz
- Environment: office building, Subset A: line-of-sight corridor, 1 to 11 m
- Motion: static, 90 s per distance
- Ground truth: transmitter-receiver distance (m)
- Source type in recordings: `rssi` (never `ranging`)
- Capabilities: positioning=no, calibration=yes, detection=no
- Mapping limits:
  - transmitters are phones, not beacons; Android receivers; one transmitter per unit
  - geometry is constructed (one-dimensional corridor), so the dataset is refused by the static-point benchmark (E_NO_POSITIONING)
  - path-loss exponent of about 1 to 1.5 reflects phone transmitters and multipath and does not transfer to beacons
  - units are grouped by (receiver, transmitter, distance); the TestID encoding is not decoded

## `uci-ibeacon-waldo`

- Title: BLE RSSI Dataset for Indoor localization and Navigation (UCI 435, Waldo Library)
- Authors: M. Mohammadi, A. Al-Fuqaha (2018)
- Citation: Mohammadi, M., Al-Fuqaha, A. BLE RSSI Dataset for Indoor localization and Navigation. UCI Machine Learning Repository, DOI 10.24432/C54G80. CC BY 4.0.
- Record: https://archive.ics.uci.edu/static/public/435/ble+rssi+dataset+for+indoor+localization+and+navigation.zip
- Licence: CC-BY-4.0. CC BY 4.0 per the UCI repository metadata (ble-datasets.md section 2C). UCI publishes no checksum, so the pin is trust on first use only. No licence file in the archive is known, so none is pinned.
- Receiver: iPhone 6S
- Transmitters: 13 iBeacons (transmit power and interval unknown)
- Environment: first floor of Waldo Library, Western Michigan University
- Motion: static, grid cells
- Ground truth: cell labels (zones); beacon and cell coordinates exist only as the picture iBeacon_Layout.jpg
- Source type in recordings: `rssi` (never `ranging`)
- Capabilities: positioning=yes, calibration=no, detection=yes
- Mapping limits:
  - only 11 percent (labelled) of the beacon-cell values are detections: no path-loss fit
  - ground truth are zone labels; coordinates need a hand-made geometry sidecar (indooro-dataset-geometry/1)
  - without the sidecar only fingerprints.csv and detection-stats.json are written (W_GEOMETRY_MISSING)
