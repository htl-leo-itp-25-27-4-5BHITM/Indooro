# Positioning technologies compared for Indooro
Status: literature study. No measurements, no purchase, no decision.

Date: 2026-12-06. Change: `compare-positioning-technologies-study` (EP-63). Checked mechanically by `scripts/docs/check-technology-study.mjs`.

This study puts four candidate radio technologies next to each other for the Indooro use case: BLE RSSI, BLE direction finding, UWB and Wi-Fi round-trip time. It reuses only sources that the repository literature notes already cite. No web search was part of it, no measurement is part of it, and where the repository has no source the cell says `source needed`.

## 1. Question and scope

Question: would another radio technology fix what BLE RSSI cannot, for the program's use case?

Scope as the program defines it (this is the scope statement of the program, not cited evidence):

- iPhone only, no Android receiver.
- Supermarket aisles, beacons at six to ten metres spacing, a one-metre walkable grid with shelves.
- Low-effort onboarding of a store, no per-store site survey.
- The app reads iBeacons through CoreLocation, which reports an averaged RSSI in ranging callbacks at about 1 Hz [R2].

Out of scope: any recommendation to switch, any measurement, any price or vendor, Android work, any change of AD-2 or of the decision rule.

## 2. Evidence rules

- Every cell of the matrix in section 5 and every line with a figure ends with an evidence tag: a reference id in square brackets (`R<n>`, several ids separated by a comma and a space) or the tag `source needed`.
- A reference id resolves in section 8 to a source that a repository literature note already cites. The column "Found in" names the repository file. The column "Status in repo note" copies the note's own wording of how much of the source was read. The tag does not upgrade that status.
- `source needed` means: the repository holds no usable source for the statement. Statements that the notes mark only as background knowledge of their author (status `[B]`) or as unknown (`[U]`) are `source needed` here.
- Legends of the notes, kept separate: `positioning-methods.md` uses `[V]` verified on the named source, `[S]` secondary only, `[B]` background knowledge of the author, `[U]` unknown. `ble-signal-literature.md` uses `yes`, `abstract`, `secondary` and `own` in the column "gelesen?".
- A figure is copied with its condition. It is not rounded, converted or combined across rows. Figures from the literature are `external`; none is a result of the team.

## 3. Candidates

### 3.1 BLE RSSI

iBeacon advertisements ranged through CoreLocation, which reports `rssi` as the average over the samples since the last report [R1]. iBeacon frames are not delivered to CoreBluetooth scan callbacks, according to an Apple staff remark in a forum thread, not official documentation [R3]. Most of the repository's literature is about this technology.

### 3.2 BLE direction finding (angle of arrival, angle of departure)

What it is: [source needed]. The repository notes contain no statement on it.

### 3.3 UWB

What it is: [source needed]. In the repository it appears only as a rejected option in the decision log [R10] and as a non-goal of the simulation lab [R11]. A remark in `positioning-methods.md` section 1.3 about needed accessories has status `[B]` and is therefore not used.

### 3.4 Wi-Fi round-trip time

What it is: [source needed]. The repository notes contain no statement on it. Wi-Fi fingerprinting, which is a different method, is reported: below 8.5 m at the 95th percentile, same area as the BLE fingerprinting figures, abstract level [R4]. A 44-day study documents radio-map drift for Wi-Fi fingerprinting, secondary level (search snippet) [R8]. Both lines are Wi-Fi fingerprinting, not round-trip time, and are not entered in the matrix.

## 4. Criteria

The criteria come from the questions the repository already asks (columns of the method table in `positioning-methods.md` section 2 and the reasons in AD-2):

1. iPhone support (what the platform delivers to an app).
2. Accuracy reported in literature (with density and environment).
3. Infrastructure per store.
4. Setup and calibration effort.
5. Device heterogeneity.
6. Body and shelf effects.
7. Power.
8. Cost class (a class, never a price).
9. Privacy.
10. Fit with the averaged RSSI that CoreLocation delivers.
11. Status in the repository's decision log.

## 5. Comparison matrix

| Criterion | BLE RSSI | BLE direction finding | UWB | Wi-Fi round-trip time |
|---|---|---|---|---|
| iPhone support | CoreLocation delivers an averaged `rssi` per beacon; iBeacon frames are hidden from CoreBluetooth according to an Apple staff remark in a visionOS forum thread, not official documentation [R1, R3] | What iPhone exposes to apps: [source needed] | What iPhone exposes to apps: [source needed] | What iPhone exposes to apps: [source needed] |
| Accuracy reported in literature | Fingerprinting with one beacon per 30 m2 (19 beacons, about 600 m2): below 2.6 m at the 95th percentile; one beacon per 100 m2: below 4.8 m; abstract level. Path-loss multilateration on an industrial shop floor: median 19.41 m at unseen positions, no better than the mean-position baseline of 19.62 m, abstract level, single author, retrospective [R4, R7] | [source needed] | [source needed] | [source needed] |
| Infrastructure per store | Beacons in the store (the program's existing setup); no further source in the notes [source needed] | [source needed] | [source needed] | [source needed] |
| Setup and calibration effort | Fingerprinting needs a per-store survey, which the decision log lists as rejected for now; effort of path-loss parameters: [source needed] | [source needed] | [source needed] | [source needed] |
| Device heterogeneity | Large variance across brands in a 15-model study, qualitative only; no iPhone-specific offset table in the notes [R6] | [source needed] | [source needed] | [source needed] |
| Body and shelf effects | Hand versus trouser pocket: more than 10 dB path-loss difference, two iPhones, contact-tracing setting [R5]; shelf attenuation: [source needed] | [source needed] | [source needed] | [source needed] |
| Power | Apple states that ranging consumes more power than region monitoring, no numeric value; one beacon datasheet estimates 16 to 48 months battery life under its stated assumptions (the note marks the row-to-configuration assignment as uncertain) [R9, R12] | [source needed] | [source needed] | [source needed] |
| Cost class | No class stated in the notes; no price is given here [source needed] | [source needed] | [source needed] | [source needed] |
| Privacy | [source needed] | [source needed] | [source needed] | [source needed] |
| Fit with averaged RSSI | Average since the last report, about 1 Hz according to a 2014 sample code comment, not guaranteed in current documentation [R1, R2] | Needs other measurements than an averaged RSSI: [source needed] | Needs other measurements than an averaged RSSI: [source needed] | Needs other measurements than an averaged RSSI: [source needed] |
| Status in decision log | Current basis of the app, not on the "Rejected for now" list [R10] | Not named in the decision log or in any repository note [source needed] | Listed under "Rejected for now"; non-goal of the simulation lab [R10, R11] | Not named in the decision log or in any repository note [source needed] |

Reading the matrix: all columns except BLE RSSI are almost entirely `source needed`. That is the finding of this study, not a defect of the table.

## 6. Relation to AD-2 and the decision rule

- AD-2 in `docs/engineering/ARCHITECTURE-DECISIONS.md` concerns the estimator behind the strategy interface (trilateration, grid Bayes filter, weighted centroid). This study concerns the radio technology underneath. A different technology would be new scope, not an estimator swap.
- UWB is "Rejected for now" in the decision log. This study neither confirms nor overturns that entry. It lists what is missing to revisit it (section 7). It does not edit AD-2 or the "Rejected for now" list.
- `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` is the decision rule for enabling a positioning estimator on real recordings. No sentence of this study satisfies or replaces that rule, and nothing here replaces the benchmark and real-recording evidence that AD-2 requires before a default changes.
- Because the study contains no measurement of the team, it cannot be used as evidence in either document.

## 7. Gaps and what would close them

Each line names the kind of evidence, never a result.

- BLE direction finding, all criteria: peer-reviewed literature or vendor documentation read in full, and an Apple platform statement on whether an iPhone app can obtain direction-finding data at all.
- UWB, all technical criteria: peer-reviewed literature or vendor documentation read in full, and an Apple platform statement on what an app can do with the chip of an iPhone in a supermarket.
- Wi-Fi round-trip time, all criteria: peer-reviewed literature or vendor documentation read in full, and an Apple platform statement on iPhone support, since the decision log lists Android as rejected.
- Infrastructure, cost class and privacy for all four columns: documentation of what a store would have to install and operate, stated as classes without prices.
- Shelf attenuation, iPhone-specific offsets and path-loss parameters for BLE RSSI: gaps that `ble-signal-literature.md` and `positioning-methods.md` already name; they are closed by the team's recordings with real iPhones under the rule in `POSITIONING_DECISION.md`, not by this study.
- Any claim that one technology would be better for Indooro: a measurement protocol that the team would run on the same walks for each technology, with its results labelled `measured` only when recorded with real devices.

## 8. References

| Id | Citation (as given in the repository note) | Found in | Status in repo note |
|---|---|---|---|
| R1 | Apple, CLBeacon.rssi (developer.apple.com/documentation/corelocation/clbeacon/rssi) | `docs/engineering/research/ble-signal-literature.md` section 1.6 and list item 13 | yes |
| R2 | Apple, sample code AirLocate, APLRangingViewController.m (2014) | `docs/engineering/research/ble-signal-literature.md` section 1.6 and list item 17 | yes (Legacy-Beispielcode); `positioning-methods.md` section 1.1 marks the same remark [S], source not opened |
| R3 | Apple Developer Forums, "Scan IBeacons on VisionPro", Aug 2025 (developer.apple.com/forums/thread/797505) | `docs/engineering/research/ble-signal-literature.md` section 1.6 and list item 18 | yes (Forumsbeitrag, keine offizielle Doku) |
| R4 | Faragher, R.; Harle, R. (2015). Location Fingerprinting With Bluetooth Low Energy Beacons. IEEE JSAC 33(11), DOI 10.1109/JSAC.2015.2430281 | `docs/engineering/research/ble-signal-literature.md` section 1.7 and list item 8 | abstract |
| R5 | Hatke, G. F. et al., BLE signal strength estimation for contact tracing, MIT Lincoln Laboratory, arXiv 2006.15711 | `docs/engineering/research/ble-signal-literature.md` section 1.3 and list item 9 | yes |
| R6 | DeepBLE: Generalizing RSSI-based Localization Across Different Devices, arXiv 2103.00252 | `docs/engineering/research/ble-signal-literature.md` section 1.4 and list item 11 | yes (qualitativ) |
| R7 | Lakhani, S. (2026). Retrospective Evaluation of Bluetooth RSSI Fingerprinting for Bin Localization on an Industrial Shop Floor. arXiv 2610.22680 | `docs/engineering/research/positioning-methods.md` section 2 and reference 6 | [V] abstract-level; read: abstract page (single-author, retrospective; lower weight) |
| R8 | Static vs. Dynamic Databases for Indoor Localization based on Wi-Fi Fingerprinting (2024). arXiv 2402.12756 | `docs/engineering/research/positioning-methods.md` section 2 and reference 18 | [S]; read: secondary (snippet) |
| R9 | Apple documentation on ranging versus region monitoring power, as quoted in the note | `docs/engineering/research/positioning-methods.md` section 1.1 (Power) | [V] |
| R10 | Decision log, "Rejected for now" list (Android, UWB, ARKit-based positioning, per-store fingerprint surveys and others) | `docs/engineering/ARCHITECTURE-DECISIONS.md` | repository decision, not a literature source |
| R11 | Non-goals of the simulation lab (UWB rejected for now in the decision log) | `openspec/changes/archive/2026-12-12-add-simulation-lab-core/design.md` | repository non-goal statement, not a literature source |
| R12 | Accent Systems, iBKS105 datasheet, rev. 3, Jan 2017 | `docs/engineering/research/ble-signal-literature.md` section 1.5 and list item 1 | yes (Zeilenzuordnung unsicher) |
