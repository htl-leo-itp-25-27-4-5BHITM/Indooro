# Positioning methods research (BLE iBeacon, iOS, supermarket aisles)

Date: 2026-12-05. Scope: Apple platform constraints, method comparison, aisle-structured environments, observation models, evaluation methodology, recommendation shortlist.

Legend for evidence status: **[V]** = verified this session on the named source (full page text or abstract page). **[S]** = secondary only (search snippet or third-party text, not opened in full). **[B]** = background knowledge of the author, not verified this session; treat as hypothesis. **[U]** = unverified / could not open.
Several fetches failed (PMC bot check, MDPI 403, Anubis walls, a binary PDF). No paper was read in full; "read" in the reference list says what was actually seen.

---

## 1. Apple platform constraints

### 1.1 CoreLocation beacon ranging
- `CLBeacon.rssi`: "The received signal strength of the beacon, measured in decibels." Discussion: "the average signal strength of the samples received since Core Location last reported the range of the beacon to your app." [V, Apple doc `clbeacon/rssi.md`, iOS 7+]. So rssi is already an average over the interval between callbacks; the window cannot be tuned.
- `accuracy` = "accuracy of the proximity value, measured in meters from the beacon"; `proximity` = relative distance; `timestamp` = when observed [V, Apple CLBeacon page]. The pages I could open do NOT state that rssi == 0 means unavailable or that accuracy < 0 means unknown. That is widely reported behaviour [B]; keep as hypothesis and guard in code. Apple also says ranging "does not offer a precise distance, nor should you rely on the strength of a beacon's signal to compute that information yourself" [V, Apple "Determining the proximity to an iBeacon device"].
- Update rate: Apple's AirLocate sample is reported to say the delegate is called at 1 Hz [S, search snippet; AirLocate source not opened]. The "Ranging for Beacons" article and the proximity article give no rate [V]. Accuracy/proximity are reported to be derived from a longer internal filter (one developer estimates about 20 s) [S, forum/blog, unverified]. Implication: `accuracy` is laggy; own pipeline should use `rssi`, not `accuracy`.
- API state: `startRangingBeacons(satisfying:)` is iOS 13+; the doc page for `startRangingBeacons(satisfying:)` shows no discussion [V]. `CLBeaconIdentityConstraint` is marked deprecated, "Use `CLBeaconIdentityCondition` instead" [V, Apple page; the page states deprecation from "iOS 27.3", which I report as written]. `CLBeaconRegion`, `startMonitoring(for:)`, `startRangingBeacons(in:)` also marked deprecated [V]. Plan a migration to `CLBeaconIdentityCondition` (+ `CLMonitor` for monitoring). Whether the new API offers per-beacon ranging with rssi at an equal or higher rate: [U], not verified (the `CLMonitor.BeaconIdentityCondition` page returned 404 via the JSON endpoint).
- Region monitoring limit: "Core Location prevents any single app from monitoring more than 20 conditions of any type simultaneously" [V, Apple "Monitoring the user's proximity to geographic regions"]. A beacon region is identified by UUID(+major+minor); one UUID region covers all store beacons, so 20 is not a constraint if all beacons share a UUID. Ranging is a separate mechanism; no beacon-count limit was found in the docs opened [U].
- Background: iOS monitors regions and wakes/launches the app on satisfied/unsatisfied changes; the app must re-create the monitor on relaunch; monitoring persists until stopped or reboot; only after first unlock post-reboot [V]. The proximity article says apps need authorization for region monitoring and "Location updates background mode to be launched", and that ranging may be stopped in background "to save power" [V]. Whether ranging continues in background: not stated [U]; for a foreground navigation screen this is irrelevant.
- Power: Apple says ranging "requires taking frequent measurements ... consumes" more than passive region monitoring, which "consumes far less power" [V]. Recommended pattern: monitor first, range only inside the store/while navigating.
- Authorization/Info.plist: sample uses `requestWhenInUseAuthorization()` [V]; `NSLocationWhenInUseUsageDescription` is the required key for that [B]. `NSMotionUsageDescription` required for CMPedometer (app crashes without it) [V, Apple CMPedometer page]. Heading/`CLHeading` needs location authorization; `trueHeading` also needs `startUpdatingLocation()` [V]. `UIBackgroundModes: location` only if background use is wanted [V per above].

### 1.2 CoreBluetooth scanning
- `CBCentralManagerScanOptionAllowDuplicatesKey = true` disables coalescing: a discovery event per advertising packet; default false coalesces; "can have an adverse effect on battery life" [V, Apple page]. Background behaviour of this key not stated on that page [U].
- iBeacon-format advertisements (Apple company ID 0x004C) are not delivered to CoreBluetooth `didDiscover` on iOS; only Core Location sees them. Evidence is developer-forum reports of iOS 8/9 era plus an unanswered Apple forum thread; no official Apple statement found [S]. Treat as "very likely, not officially documented, re-test on current iOS".
- Alternatives giving per-packet RSSI: if beacon firmware can also advertise a second frame (Eddystone-UID or a vendor manufacturer-data frame with a non-Apple company ID, or a service UUID), CoreBluetooth with AllowDuplicates delivers per-packet RSSI at advertising rate (not capped at 1 Hz) [B for the mechanism; not verified]. One forum thread reports RSSI reads via `readRSSI` only about once per second, which is a different API (connected peripherals) and should not be confused with scan callbacks [S]. Cost: more energy, more beacon-side config (dual advertising halves airtime per frame type, [B]), and in background scanning requires service UUID filter [B]. Faragher & Harle measured the power cost of continuous scanning [V abstract only; value not seen].
- Multichannel note: BLE advertisements go out on 3 channels (37/38/39) with different RSS; averaging over channels vs per-channel handling matters (Cambridge paper argues per-channel RSS causes artificially high survey variance) [S]. CoreLocation hides channel, so only the average is available.

### 1.3 CoreMotion / heading / ARKit / UWB
- `CMPedometer`: live step count, distance, floors; `startUpdates(from:)`; availability checks for step counting, distance, pace, cadence; needs `NSMotionUsageDescription` [V]. Update latency, granularity, and delivered rate are NOT in the doc page [U]; commonly reported as coarse and batched (seconds) [B]. For navigation it is better to run own step detection from `CMMotionManager` device motion than to rely on pedometer cadence [B recommendation].
- `CMMotionManager`: device motion = fused attitude, rotation rate, user acceleration, gravity, calibrated magnetic field; `deviceMotionUpdateInterval` set in seconds; no max rate stated on the page (100 Hz is commonly stated [B], not verified); only one CMMotionManager per app; reference frames via `startDeviceMotionUpdates(using:)`, e.g. `.xArbitraryZVertical` [V page; frame names from [B]]. Using `.xArbitraryCorrectedZVertical`/magnetometer frames brings in magnetic disturbance [B].
- `CMMotionActivityManager` (stationary/walking/automotive classification): not opened [U]; [B] exists with confidence levels and some latency.
- `CLHeading`: `headingAccuracy` is "the maximum deviation (degrees) between the reported heading and the true geomagnetic heading" [V]. Negative-invalid convention and indoor disturbance by steel shelving/refrigeration are [B]; I found no measured supermarket magnetic-disturbance numbers. Rate heading as unreliable near shelves until measured; gyro-integrated yaw (relative heading) plus the aisle graph's own orientation is the safer source [recommendation, not evidence].
- ARKit world tracking (VIO) as relative motion: not verified this session [U]; [B]: needs camera view of textured scene (phone held up, not in pocket/cart-holder), is battery/thermal heavy, loses tracking in repetitive/low-texture scenes, requires camera permission and privacy discussion in a store. Out of scope for a v1 but possible later as opt-in.
- Nearby Interaction/UWB: needs UWB accessories (U1/U2 chip phones + UWB beacons); out of scope hardware-wise [B, not verified].
- iOS 17/18+ changes relevant here: `CLMonitor` (async events, replaces region monitoring; `CLCircularGeographicCondition` etc.) [V]; `CLLocationUpdate` live updates [B, not opened]. Condition limit 20 [V].

### 1.4 Energy
Verified only qualitatively: ranging is more power-hungry than monitoring; AllowDuplicates scanning costs battery [V]. No numeric mAh/h figures found. Must be measured on device (Instruments Energy Log) for: ranging only, ranging + device motion 50 Hz, + CMPedometer.

---

## 2. Method comparison (BLE RSSI)

Accuracy figures below are only those I could attribute to a source I saw. Many papers report mean/95th percentile with differing protocols; do not compare numbers across rows naively.

| Method | Reported accuracy (source, density, environment) | Setup/calibration per store | Phone compute | Robustness (devices, body) | Failure modes |
|---|---|---|---|---|---|
| Per-beacon filters (moving avg, median, EMA, Kalman, maximal) | Bayesian filters (KF, PF, nonparametric) up to 30% proximity gain within 3 m vs 20-sample moving average [S, Mackey 2020]; maximal-value filter into PF >20% positioning gain [S, IPIN 2022 abstract]; KF recommended at ~5 m, PF sometimes enough [S, Polish journal]; median best in a thesis [S]. No consensus winner. | Low (tune process/measurement noise; can use generic). | Trivial. | Does not fix device offset or body shadowing. At 1 Hz already averaged by iOS, so filter gain is smaller than papers using raw 10 Hz packets [B inference]. | Lag; filter state resets when beacon drops; rssi=0 gaps. |
| Strongest beacon / proximity | Not quantified in sources I opened. [B] error about half the spacing. | None. | Trivial. | Fails with multipath fading, body shadowing flips the strongest beacon. | Aisle ambiguity when beacon is at aisle end; ping-pong between two beacons. |
| Weighted centroid | WCWCL best at 5.7 m at 95th percentile in crowded Dresden study; "centroid most resistant to noise/outliers but biased" [S, TU Dresden paper + snippet; paper not opened]. | Low (needs beacon coordinates, optional tx power). | Trivial. | Robust but biased toward beacon centroid; edges pulled inward. | Bias at store perimeter; rssi-to-weight exponent needs tuning. |
| Trilateration / (weighted, robust) least squares | Calibrated path-loss multilateration median 19.41 m at unseen positions, no better than mean-position baseline (19.62 m) in an industrial shop floor with 24 relays [V abstract-level, arXiv 2610.22680, single author, retrospective, data from 2019]; fingerprinting beat trilateration in a Sensors comparison [S]. | Low-medium (path-loss exponent, tx power per beacon, ideally per-area). | Low. | Poor: shadowing and multipath bias distance; device offsets shift all distances. | Ill-conditioned geometry with spacing 6-10 m and 2-3 visible beacons; outliers dominate; inversion amplifies noise. |
| Fingerprinting kNN/WkNN / probabilistic | Faragher & Harle: <2.6 m at 95% with 1 beacon/30 m^2 (19 beacons, ~600 m^2); <4.8 m at 1/100 m^2; WiFi <8.5 m; one-shot positions [V, Cambridge page]. Lincoln wholesale store ~2.5 m at ~30 m^2/beacon [S]. Industrial shop floor RF: median 0.66 m at surveyed spots, 9.42 m at unseen positions [V abstract-level]. Dresden: fingerprinting "heavily impacted by the crowd" [S]. | High: survey of grid points. Example: 90 positions x 2 min = 19,034 samples in the shop-floor set [V]; no labour hours reported there. I found no quantified BLE survey-effort literature [U]. | kNN over a few hundred points: cheap. | Device offset hurts unless rank/normalised; body/crowd changes hurt [S]. | Radio-map drift: documented for WiFi (44-day study, error trend up) [S]; no BLE drift curve found [U]. Beacon moved/battery swap invalidates map. |
| Bayesian grid filter / HMM on grid or graph | Hybrid smartphone HMM (grid filter + Viterbi) fusion exists [S, Sensors, PMC3571834/PMC4721787 snippets]; no clean supermarket numbers found. | Low if likelihood is model-based (see section 4); high if fingerprint-based. | Moderate: grid of N cells x beacons per update; 1 m grid of a few thousand cells at 1 Hz is cheap on a phone [B]. | Handles missing beacons gracefully (just fewer terms); temporal smoothing. | Mis-specified sigma/path loss yields confidently wrong posterior; need robust (heavy-tailed) likelihood. |
| Particle filter with map constraint | BLE+PDR map-aware PF improves >=20% vs plain PF [S, IEEE Access 2021 snippet]; FP-BP (BLE+PDR+floor plan, GML + PF + map correction) 1.14 m mean in real time, >29% better than floor-plan-fused baselines; site and density not stated in what I saw [V abstract page]. | Low-medium (floor plan, beacon positions). | Moderate (a few hundred to thousand particles OK on phone [B]). | Wall/shelf crossing kills particles; depletion risk noted by authors [S]. | Particle depletion, kidnapped-robot recovery needs injection; cost of tuning. |
| PDR + BLE fusion / EKF | Same FP-BP result above. EKF fusion numbers not obtained [U]. | Low; needs step length/heading calibration. | Low (EKF) to moderate. | Heading error from magnetometer indoors; cart/pocket carry modes break step detection. | Heading drift; phone-in-hand vs cart; step-length error accumulates. |
| Map matching onto corridor/aisle graph (Viterbi/CRF) | MapCraft (Oxford, IPSN 2014) uses the floor plan as a spatial graph with Viterbi/CRF; I could not open the paper so no numbers [S, abstract snippet]. | Low (graph from floor plan). | Low (Viterbi over small graph). | Removes through-wall jumps; relies on correct graph. | Wrong edge choice at junctions; stuck on wrong aisle if likelihood is biased. |
| Zone/aisle classification | Not quantified in the supermarket sources I opened. Room-level is the established strength of BLE; aisle level is harder [S]. | Low if model-based; high if learned. | Trivial. | Best matches product goal. | Aisles closer than ~beacon spacing are separated only by shelf attenuation. |

Other evidence: Lymberopoulos et al. (IPSN 2015) compared 22 solutions in one unfamiliar space, ranked by average error over 20 points [S]; details not read. Zafari et al. (IEEE COMST 2019) survey exists, accuracy per technology not extracted [S]. Body shadowing: when the body blocks the path, all three channels drop together (unlike per-channel fading), which could serve as a blockage detector [S, Naghdi & O'Keefe-related snippet]; no dB values found [U].

---

## 3. Aisle-structured environments

- No paper found that evaluates BLE supermarket navigation with aisle-correctness as the primary metric. Published retail items: (a) a Sensors 2019 two-floor grocery store BLE shopper tracking study (MDPI 1424-8220/19/20/4550) [U: page 403; only a search snippet says it compares positioning techniques in a live store; exact numbers unverified]; (b) Lincoln/IPIN 2016 shopper positioning in a wholesale store: about 2.5 m at roughly 30 m^2 per beacon [S]; (c) Faragher & Harle testbed (office, not retail) [V]. Patent text notes RSSI instability in cluttered retail and front/back ambiguity of symmetric antenna pattern [S].
- Graph/HMM/Viterbi: MapCraft treats the map as a graph and uses Viterbi/CRF so paths violating map constraints are excluded [S]; HMM+PDR+BLE ("Enhanced PDR-BLE compensation based on HMM and AWCLA", Sensors 2021) [S, title only]; WLAN smartphone HMM with Viterbi [S]. I found no library, warehouse or supermarket paper specifically on topological/aisle HMM with BLE RSSI. Gap, not proof of absence.
- Evaluating by zone correctness: ISO/IEC 18305 lists floor and zone detection probability among its metrics [S, preview TOC]; hence "aisle hit rate" is standard-compatible.
- Beacon density in BLE literature: 1 per 30 m^2 gives about 2.5-2.6 m (95%/avg depending on source), 1 per 100 m^2 about 4.8 m at 95% [V for Faragher]. Indooro's 6-10 m spacing (roughly 36-100 m^2 per beacon if on a square lattice) is therefore in the sparse half of reported ranges; expect meter-class, not sub-meter.

---

## 4. Observation models without RSSI-to-distance inversion

- Likelihood of the whole RSSI vector given a candidate cell: p(r | x) = prod_i N(r_i; P0_i - 10 n log10 d_i(x) - shelf_loss(x,i), sigma^2), with missing beacons treated as censored (below-sensitivity) observations. This is the log-distance model used forward, not inverted. FP-BP's grid-based maximum likelihood (GML) step is a published example of a grid-likelihood BLE estimator [V abstract page; model details not seen]. Wang et al. 2022 weight particles with a Gaussian BLE ranging-error model [S].
- Rank/comparison-based: rank-based fingerprinting (Machaj et al., IPIN 2011) is described as invariant to bias and scaling (device offsets) [S snippet from the TUNI PDF; paper not opened]; Spearman and Kendall-tau variants exist [S]; BLE RSSI-ranking system for generic smartphones (IEEE 7943542) exists, abstract not opened [U]. Equivalent in model-based form: compare the ordering of beacons by RSSI to the ordering of expected RSSI at candidate cells (pairwise likelihood P(r_i > r_j | x)). This needs no per-store survey [B inference].
- Differential RSSI (r_i - r_j) cancels a constant per-device offset [B].
- Evidence that these beat trilateration: mixed. Fingerprint/likelihood approaches beat trilateration in one comparison [S]; shop-floor retrospective shows multilateration at mean-baseline level [V]. I did NOT find a controlled study of model-based likelihood vs trilateration with matched data; treat "more robust" as a hypothesis to test in Indooro's own logs.

---

## 5. Evaluation methodology

- ISO/IEC 18305:2016 (NIST-led, published Nov 2016, confirmed 2022, paywalled): scenarios, test-site selection, ground truth from surveyed points or reference system, black-box testing, metrics including floor/zone detection probability, error means and covariance [S, TOC preview only; exact definitions [U]].
- EvAAL/IPIN: error = Euclidean distance between estimate and ground-truth; score based on the 75th percentile (EvAAL 2011), rescaled to 0-10 [S, snippet of 2011 paper]; framework basis for IPIN competitions since 2014 [S]. Whether current IPIN still uses P75: [U]. Potortì et al. (Sensors 2017) describe the EvAAL framework on IPIN 2016 [V abstract; metric detail not in what I saw].
- Reporting: CDF plus P50/P75/P90/P95, mean and max, plus zone-hit rate and a "stability" metric (jump rate, path jitter) [recommendation; not from a single source].
- Train/test leakage in simulation [B]: do not tune sigma/path-loss exponents on the same walks you score; separate tuning scenarios from held-out stores/layouts/seeds; do not feed simulator's true parameters to the estimator; split by trajectory (not by sample) and by store.
- Sim-to-real: BLE-specific evidence: Kawecki et al. 2022 (Remote Sensing 14(9):1992) compared fingerprinting with measured vs simulated RSSI maps (ray tracing, multiwall) and conclude simulation can stand in for costly surveys in large buildings [S abstract; numbers [U]]. Cellular/mmWave results show a persistent gap (e.g. 25 m on synthetic vs 184 m on real in one RF task) [S] and that ray tracing may preserve spatial structure but not absolute levels [S]. I found no study training on simulated BLE and testing on real BLE [U]. Conclusion: simulation is valid for relative comparison of algorithms and for stress tests, not for absolute accuracy claims; require a real-walk validation set.

---

## 6. Recommendations (author's reasoning, NOT cited evidence)

Constraints: iOS only, about 1 Hz averaged RSSI, 6-10 m spacing, no survey, 1 m grid with shelves, existing Kalman -> distance -> solver -> jump-gate -> projection pipeline, optional steps/heading.

**A. Grid Bayes filter / HMM with model-based likelihood (replaces distance inversion + solver).** State = walkable cell (or aisle-graph node). Predict with walking-speed motion kernel restricted to walkable neighbours; update with forward log-distance likelihood plus shelf penalty and censoring of missing beacons; output posterior, cell = MAP or mean projected to walkable cell, aisle = argmax of aisle mass. Benefit: no inversion, graceful with 2-3 beacons, natural aisle probability, naturally stable. Risk: model mismatch (sigma, n, shelf loss), per-device offset. Mitigate with a learned global device offset (estimated online as a nuisance parameter) or rank-based term. Compute low-moderate. Setup: beacon coordinates + tx power only.

**B. Map-constrained particle filter (or A plus particles) with optional step/heading control input.** Same likelihood as A, particles sample continuous positions, shelf crossing kills particles, steps/gyro heading as motion prior when flag is on. Benefit: uses PDR when available, literature gains of >=20% over plain PF with BLE+PDR [S]. Risk: particle depletion, tuning, heading reliability in a store, more battery. Only worth it if A shows aisle confusion that motion cues fix.

**C. Minimal-change upgrade of the current pipeline: robust solver + aisle-graph HMM on top.** Keep Kalman/solver; add Huber/Student-t loss, geometry-aware gating, and a Viterbi/forward filter over aisle segments using solver output plus per-aisle RSSI likelihood. Benefit: lowest rewrite risk, quick. Risk: inherits inversion errors (shop-floor evidence shows multilateration at baseline level [V]).

What must be measured to decide (all with ground truth walks, per ISO/EvAAL style reporting):
1. Per-beacon RSSI vs distance in the real store at 1 Hz from CoreLocation: path-loss n, sigma, shelf attenuation, device offset between at least 3 iPhone models, body-shadow (hand vs cart vs pocket).
2. Aisle hit rate, P50/P75/P90/P95 error, jump rate and dwell stability for A/B/C on recorded raw logs (replay), not only simulation.
3. Whether `rssi==0` gaps and the 1 Hz averaging cause dropouts at 6-10 m spacing.
4. Heading quality (headingAccuracy, gyro drift) and step detection in cart vs hand carry before investing in B.
5. Energy per hour for ranging + motion.
6. Whether a second advertising frame (non-Apple company ID) in beacon firmware is feasible, and the real-packet RSSI rate and battery impact on beacons.

---

## References

1. Faragher, R.; Harle, R. (2015). Location Fingerprinting With Bluetooth Low Energy Beacons. IEEE JSAC 33(11):2418-2428. DOI 10.1109/JSAC.2015.2430281 (DOI from search result). https://www.cl.cam.ac.uk/~rkh23/site/publication/pub42. read: abstract (project page) -> numbers verified.
2. Potortì, F. et al. (2017). Comparing the Performance of Indoor Localization Systems through the EvAAL Framework. Sensors (PMID 29027948). https://read.qxmd.com/read/29027948/ . read: abstract; metrics not seen.
3. Lymberopoulos, D.; Liu, J.; et al. (2015). A Realistic Evaluation and Comparison of Indoor Location Technologies: Experiences and Lessons Learned. IPSN 2015, pp. 178-189. DOI 10.1145/2737095.2737726. read: secondary (search summaries).
4. Zafari, F.; Gkelias, A.; Leung, K. K. (2019). A Survey of Indoor Localization Systems and Technologies. IEEE Commun. Surveys & Tutorials 21(3). arXiv:1709.01015. read: secondary (search summary).
5. Pan, W.; Yang, Y.; Chen, M.; Wei, D.; Guo, C.; Mao, S. (2025). Fusing Bluetooth With Pedestrian Dead Reckoning: A Floor Plan-Assisted Positioning Approach. arXiv:2504.09905 (v3 Oct 2025). https://arxiv.org/abs/2504.09905. read: abstract page.
6. Lakhani, S. (2026). Retrospective Evaluation of Bluetooth RSSI Fingerprinting for Bin Localization on an Industrial Shop Floor. arXiv:2610.22680. https://arxiv.org/abs/2610.22680. read: abstract page (single-author, retrospective; lower weight).
7. Mackey, A.; Spachos, P.; et al. (2020). Improving BLE Beacon Proximity Estimation Accuracy through Bayesian Filtering. arXiv:2001.02396 (author list/venue from search snippet only). read: secondary (PDF fetch failed).
8. Live RSSI Filtering for Indoor Positioning with Bluetooth Low-Energy (2022). IPIN 2022. DOI 10.1109/IPIN54987.2022.9918138. read: secondary (snippet).
9. Machaj, J.; Brida, P.; Piché, R. (2011). Rank based fingerprinting algorithm for indoor positioning. IPIN 2011. https://trepo.tuni.fi/bitstream/10024/128599/1/machaj_rank_based_fingerprinting_algorithm_for_indoor_positioning.pdf (author list from memory [B]). read: secondary (fetch blocked).
10. A BLE RSSI ranking based indoor positioning system for generic smartphones (2017). IEEE conference, https://ieeexplore.ieee.org/abstract/document/7943542. read: secondary (title/snippet).
11. MapCraft / "Lightweight Map Matching for Indoor Localisation" (2014), Oxford, IPSN 2014 (author list unverified). https://www.cs.ox.ac.uk/files/6677/MapCraftPublishedIPSN14.pdf (author list [B]). read: secondary (fetch blocked).
12. Probabilistic Multi-Sensor Fusion Based Indoor Positioning System on a Mobile Device (2015). Sensors. https://pubmed.ncbi.nlm.nih.gov/26694387/ . read: secondary (snippet).
13. Enhanced PDR-BLE Compensation Mechanism Based on HMM and AWCLA (2021). Sensors. read: secondary (title in snippet only).
14. Trilateration, Fingerprinting, and Centroid: Taking Indoor Positioning with Bluetooth LE to the Wild (TU Dresden). https://fis.tu-dresden.de/ ... read: secondary (snippet; page blocked).
15. Dickinson et al. / Indoor positioning of shoppers using a network of Bluetooth Low Energy beacons (2016). IPIN 2016, Univ. of Lincoln repository. read: secondary (snippet; fetch 403; author list [U]).
16. Sensors 2019, 19(20), 4550 (grocery-store BLE study). https://www.mdpi.com/1424-8220/19/20/4550. read: not opened (403); only snippet. Pairing with PMC6832989 uncertain [U].
17. Kawecki, Hausman, Korbel (2022). Performance of Fingerprinting-Based Indoor Positioning with Measured and Simulated RSSI Reference Maps. Remote Sensing 14(9):1992. https://mdpi.com/2072-4292/14/9/1992. read: secondary (snippet).
18. Static vs. Dynamic Databases for Indoor Localization based on Wi-Fi Fingerprinting (2024). arXiv:2402.12756 (44-day drift). read: secondary (snippet).
19. ISO/IEC 18305:2016, Test and evaluation of localization and tracking systems. https://webstore.iec.ch/publication/26165. read: secondary (TOC preview in search).
20. Apple: CLBeacon.rssi. https://developer.apple.com/documentation/corelocation/clbeacon/rssi.md. read: full page.
21. Apple: CLBeacon; Determining the proximity to an iBeacon device; startRangingBeacons(satisfying:); CLBeaconIdentityConstraint (JSON docs endpoints under developer.apple.com/tutorials/data/documentation/corelocation/...). read: full page (via fetch summarizer).
22. Apple: Monitoring the user's proximity to geographic regions (CLMonitor, 20-condition limit). read: full page (summarized).
23. Apple: Ranging for Beacons (sample). https://developer.apple.com/documentation/corelocation/ranging-for-beacons.md. read: full page.
24. Apple: CBCentralManagerScanOptionAllowDuplicatesKey; CMPedometer; CMMotionManager; CLHeading. read: full pages (summarized).
25. Apple Developer Forums threads 722692, 25580, 95222 (iBeacon not visible to CoreBluetooth; scan-response filtering; RSSI read rate). https://developer.apple.com/forums/thread/722692 etc. read: secondary (snippets only).

## Unverified / open items
- rssi == 0 and negative accuracy semantics; ranging rate 1 Hz (only via sample-code snippet); internal ~20 s accuracy filter.
- Whether `CLBeaconIdentityCondition`/CLMonitor ranging gives the same data/rate; beacon count limit for ranging; background ranging.
- iBeacon invisibility to CoreBluetooth on current iOS (only old forum reports).
- CMPedometer latency/granularity, CMMotionActivityManager, ARKit, Nearby Interaction, CLLocationUpdate details; 100 Hz device-motion cap.
- Supermarket BLE numbers (grocery Sensors 2019 paper not opened), MapCraft results, rank-based accuracy numbers, EKF fusion numbers, BLE survey-effort hours, BLE radio-map drift, BLE sim-to-real, body-shadow dB, current IPIN metric, ISO 18305 formal definitions.
- Ref. 6 and Ref. 5 dates/figures come from abstract pages only; arXiv IDs as shown by the tool.
