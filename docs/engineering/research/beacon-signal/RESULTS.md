# Beacon signal research: results

Date 2026-12-05; section 2 and `sprint_simulation_results.json` regenerated 2026-12-07 in the pinned environment (workflow `simulated-outputs`, simulated; no value measured by the team). German sprint report for team and teacher: `../../SPRINT-BEACON-RESULTS.md`.
Parameters and their origin: `PARAMETERS.md`. Literature: `../ble-signal-literature.md`. Datasets: `../ble-datasets.md`.

**No result in this file was measured by the Indooro team.** Section 1 is computed from a public real dataset
(class EXT). Section 2 is simulation (class SIM). The team owns no real recording yet.

Reproduce (from `tools/sim-lab`, Python venv with numpy, scipy, matplotlib):

```
python experiments/uji_library.py --data <path to UJI data> --out ../../docs/engineering/research/beacon-signal
python experiments/sprint_beacon_signal.py --out ../../docs/engineering/research/beacon-signal
```

Fixed seeds (`20261205`, `20261209`). Raw numbers: `uji_library_results.json`, `sprint_simulation_results.json`.

## 1. External real data: UJI library dataset (EXT)

Source: Mendoza-Silva et al., "BLE RSS measurements dataset for research on accurate indoor positioning",
DOI 10.5281/zenodo.1618692, CC BY 4.0. University library with book shelves, aisles about 0.9 m, 24 Accent
iBKS 105 beacons at −12 dBm, three Android phones, static points only. The beacon model is the same family as the
Indooro test-room beacons (iBKS). Everything else differs from Indooro: Android scans instead of iOS ranging,
books instead of groceries, standing instead of walking.

| Quantity | Value | Remark |
| --- | --- | --- |
| Path-loss exponent n | 2.25 – 2.64 | truncated regression, two campaigns |
| Loss per book shelf crossed | 1.1 – 2.1 dB | shelf about 0.9 m deep |
| Residual standard deviation | 6.2 – 6.4 dB | after distance and shelves |
| Standard deviation at a fixed point | median 3.8 dB (P25 2.7, P75 5.4, P90 7.5) | 2390 point/beacon groups |
| Offset between phone models | 17 – 19 dB (σ 4.4 dB) | two phones against the third |
| Scan detection rate, line of sight under 3 m | 0.66 | Android scan timing, not range |
| Fitted RSSI at 1 m | −43 … −45 dBm (Galaxy A5), about −61 … −64 dBm (other two phones) | data sheet: −66 … −68 dBm; the A5 reads about 18 dB higher, cause unknown |

Positioning on the aisle campaign (24 points, calibration on the other campaign, 5 scans per estimate, 24 beacons,
about one per 7 m²):

| Method | Median error | Correct aisle | Wrong aisle |
| --- | --- | --- | --- |
| Trilateration with the constants of the Indooro app (−72 dBm, n 2.8) | 1.7 – 3.5 m | 8 – 38 % | 24 – 52 % |
| Weighted centroid of the 4 strongest beacons | 1.1 – 1.2 m | 52 – 58 % | 8 – 15 % |
| Bayes grid filter, shelf-aware, with offset hypotheses | 1.0 – 1.4 m | 50 – 68 % | 2 – 10 % |
| kNN fingerprint (3 neighbours, survey points in corridors only) | 2.3 – 2.4 m | 8 – 16 % | 12 – 19 % |
| Any model-based method calibrated on one phone, used on another, without offset handling | 7 – 14 m | 0 % | |

Ranges are over the three phones. With 8 instead of 24 beacons the Bayes filter reaches a median of 1.6 – 2.1 m
and 29 – 46 % correct aisle. "Correct aisle" is strict here: aisles are 0.9 m wide.

Findings that carry over to Indooro with reasonable confidence:

1. One RSSI value determines distance only roughly: about 6 dB spread means a factor of about 1.8 in distance.
2. The device offset is larger than every other effect. A fixed reference RSSI (the app uses −72 dBm for every
   phone and every beacon) cannot work across devices. The estimator must estimate the offset or use RSSI
   differences.
3. Using the shelf map in the signal model reduces wrong-aisle decisions.
4. At this very high beacon density a simple weighted centroid is nearly as good as the Bayes filter. The
   advantage of the model-based filter has to show at the lower densities Indooro can afford; with 8 beacons
   the data set is too small to decide this.

## 2. Simulation (SIM)

Demo supermarket from the repository (`default-layout.json`, 40 m × 60 m), beacon grids with 6, 8 and 10 m
spacing, random shopping tours, 10 runs per case, iOS ranging at 1 Hz. The estimators use parameters that differ
from the simulated world on purpose (different shelf-loss model and value).

### 2.1 Signal

- RSSI at 1 m about −66 dBm, at 4 m −79 dBm, at 10 m −87 dBm; spread 5 – 6 dB at every distance. Each point
  of these curves is a mean over a few simulated placements with one shadowing draw each, so single points are
  accurate to a few dB only.
- User's body in the path: about −10 dB; packet reception at 10 m falls from 69 % to 21 %.
- Three shelves in the path at 4 m: −5 dB.
- Distance from one RSSI value, model calibrated: median error 0.3 m at 1 m, 1.4 m at 4 m, 2.7 m at 10 m.
  With the app constants: 6.1 m error at 10 m (estimate 3.9 m). With a phone that reads 8 dB lower: estimate
  20.2 m at 10 m.

### 2.2 Filters on one RSSI stream (1 Hz)

| Filter | Std standing (dB) | Seconds to reach 90 % after a step 2 m → 8 m |
| --- | --- | --- |
| none | 2.7 | 1 |
| moving average 5 | 1.1 | 5 |
| median 5 | 1.3 | 4 |
| EMA α 0.3 | 1.0 | 7 |
| Kalman Q 1 R 12 | 0.9 | 8 |

Smoothing buys stability with delay. At walking speed (1 m/s) 5 – 8 s delay is 5 – 8 m, more than an aisle
width. Filtering RSSI harder cannot solve the aisle problem.

### 2.3 Positioning, 8 m beacon spacing (41 beacons, one per 58 m²), mean of 10 runs ± standard deviation

| World | Estimator | Median error (m) | P90 (m) | Correct aisle | Wrong aisle |
| --- | --- | --- | --- | --- | --- |
| Standard | Trilateration, app constants | 4.7 ± 0.4 | 8.4 | 34 % | 37 % |
| Standard | Trilateration, calibrated | 6.1 ± 0.9 | 10.1 | 22 % | 43 % |
| Standard | Bayes grid, no map in signal model | 1.7 ± 0.5 | 3.7 | 71 % | 10 % |
| Standard | Bayes grid, shelf-aware + offset | 1.3 ± 0.3 | 3.1 | 79 % | 9 % |
| Other device (−8 dB) | Trilateration, app constants | 4.7 | 7.9 | 34 % | 33 % |
| Other device (−8 dB) | Trilateration, calibrated | 10.2 | 14.5 | 9 % | 50 % |
| Other device (−8 dB) | Bayes grid, shelf-aware + offset | 1.9 | 3.9 | 70 % | 14 % |
| Shelves nearly transparent (0.5 dB/m) | Bayes grid, no map | 1.5 | 3.4 | 72 % | 10 % |
| Shelves nearly transparent (0.5 dB/m) | Bayes grid, shelf-aware + offset | 2.0 | 4.3 | 63 % | 24 % |
| Shelves strong (4 dB/m) | Bayes grid, shelf-aware + offset | 1.8 | 3.7 | 71 % | 12 % |
| Interval 1 s, 30 % loss | Bayes grid, shelf-aware + offset | 2.1 | 4.4 | 66 % | 12 % |

Beacon density, standard world, Bayes grid shelf-aware + offset:

| Spacing | Beacons | m² per beacon | Median error | Correct aisle | Wrong aisle |
| --- | --- | --- | --- | --- | --- |
| 6 m | 72 | 33 | 1.0 m | 83 % | 6 % |
| 8 m | 41 | 58 | 1.3 m | 79 % | 9 % |
| 10 m | 25 | 96 | 1.8 m | 68 % | 15 % |

Trilateration with app constants at the same densities: 4.2 / 4.7 / 5.8 m median, 44 / 34 / 25 % correct aisle.

### 2.4 Conclusions from the simulation

1. In all seven world variations the Bayes grid filter has a lower median error than the Python trilateration
   comparator (factor 2.5 – 3.6) and a lower wrong-aisle rate (reduction 50 – 77 %). This is a sensitivity study
   on one layout with one parameter changed at a time, not a proof of a general ranking. It motivates building
   the filter as a candidate (AD-2), nothing more.
2. Calibrating trilateration does not help and can hurt: the calibrated distance model has no notion of shelves
   and device offsets, so correct constants for line of sight produce over-long distances behind shelves.
3. The shelf-aware model is only an advantage when its shelf loss is roughly right. With nearly transparent
   shelves it is worse than the model without map (24 % against 10 % wrong aisle). Shelf loss must be measured
   per store (AD-9, commissioning walk).
4. The Bayes prototype is less stable than trilateration: share of steps above 2 m/s 11 – 16 % in most
   worlds, 20 % with nearly transparent shelves and 24 % with slow advertising, against 5 – 9 % for
   trilateration. Its output needs a motion-consistent read-out. This is a requirement for the Swift
   implementation.
5. Even the best case leaves 6 – 15 % wrong-aisle time. Navigation has to handle uncertainty explicitly (AD-3).

## 3. Limits

- Bias in favour of the Bayes filter: simulator and filter share the model family (log-distance, straight-line
  shelf attenuation on the same grid) and several constants (−65 dBm, n 2.3, 0.3 m clamp, −95 dBm threshold); the
  simulated shopper walks on the same 4-connected cells the filter can occupy; one layout; no separate tuning and
  scoring sets.
- The Python trilateration comparator differs from the Swift pipeline in filtering, freshness window, solver
  weights, gating and projection. It is not the app.
- Metrics: missing fixes are excluded from the aisle shares and from the metre percentiles; an estimate in an
  unlabelled cell is "not correct" but not "wrong aisle"; a missing fix hides a jump. The Bayes filter always
  returns a point, so its failure rate of 0 says nothing about quality. P90 values are means of per-run P90.
  The simulation and the UJI analysis use different denominators; their percentages are not comparable.
- UJI: the detection-rate parameter was fitted on both campaigns (a leak into the test campaign); kNN had survey
  points in corridors only; the aisle label uses shelf proximity within 1.2 m on both sides; the reduction from
  24 to 8 beacons uses one fixed subset.
- Parameter coverage: decorrelation distance and transmit power were not varied; device offset only with one
  sign in the positioning experiment.

- The simulation shows the order of methods under stated assumptions. It does not predict the accuracy in a real
  store. Shelf loss, decorrelation distance, transmit power, advertising interval and iPhone offsets are
  assumptions (see `PARAMETERS.md`).
- The trilateration estimator in the simulation is a Python approximation of the app pipeline, not the app code.
  The benchmark harness (`add-positioning-benchmark-harness`) will run the real Swift code.
- The app's preferred input is not RSSI but the `accuracy` value of CoreLocation ranging, which Apple computes
  from RSSI and the beacon's advertised measured power with an undocumented method
  (`BeaconMeasurementStore.swift:84-113`). The RSSI formula with −72 dBm and n 2.8 is the fallback path. The
  simulated "trilateration, app constants" corresponds to the fallback path. How the ranging path behaves can
  only be answered with real iPhone recordings.
- Metric detail: "correct aisle" is computed over epochs that have an estimate. Epochs without an estimate count
  as failures only (trilateration: up to 24 % in the −8 dB case; Bayes: 0 %). This favours trilateration
  slightly. The benchmark harness will use a four-way split (correct, wrong, undecided, failed).
- The Bayes filter was developed on the same simulator family. Part of its advantage can be an artefact. The UJI
  result is the only independent check so far, and it is static and Android.
- UJI: three Android phones, one building, static points.
- No statement about battery, CPU load, or behaviour with crowds.
