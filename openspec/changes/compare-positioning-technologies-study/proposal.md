## Why

The team asks, in every discussion about accuracy, whether another radio technology (UWB, BLE direction finding, Wi-Fi round-trip time) would fix what BLE RSSI cannot. Today the answer is one line in `docs/engineering/ARCHITECTURE-DECISIONS.md` ("Rejected for now": "Android, UWB, ARKit-based positioning, ...", line 140) and a few unverified remarks in `docs/engineering/research/positioning-methods.md` section 1.3 ("Nearby Interaction/UWB: needs UWB accessories ... [B, not verified]"). There is no document that puts the four candidates next to each other for this use case (iPhone only, supermarket aisles, 6-10 m beacon spacing, low-effort onboarding, no site survey) with the evidence that exists in the repository and with the gaps stated.

Evidence in the repository (verified in this worktree):

- BLE RSSI is documented in depth: `docs/engineering/research/positioning-methods.md` (Apple platform constraints section 1, method table section 2, evaluation section 5), `docs/engineering/research/ble-signal-literature.md` (path loss, fading, body, devices, accuracy table 1.7), `docs/engineering/research/ble-datasets.md`.
- UWB appears only as a rejected option (AD-2 list, line 140) and in `positioning-methods.md` section 1.3 as background knowledge without a source. `openspec/changes/add-simulation-lab-core/design.md` line 24 lists UWB as a non-goal.
- BLE direction finding (angle of arrival / departure) and Wi-Fi round-trip time: no occurrence in `docs/` or `openspec/` (grep for `aoa`, `direction finding`, `rtt`, `angle of arrival` finds nothing relevant). Wi-Fi fingerprinting appears only as a comparison number (`ble-signal-literature.md` table 1.7: below 8.5 m at 95 % against below 2.6 m for dense BLE, Faragher and Harle 2015, abstract level) and a drift remark in `positioning-methods.md` section 2.
- The decision rule for switching a positioning method is `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` (at least 3 real evaluation runs, no synthetic data) plus AD-2 and its amendment (the grid Bayes filter is only a candidate; the default changes only on benchmark plus real iPhone recordings).

A study that says what is known, what is only background knowledge and what is missing prevents two failure modes: arguing from memory, and quoting a number whose source nobody can find.

## What Changes

- New study document `docs/engineering/research/positioning-technologies-comparison.md`: the four candidate technologies (BLE RSSI, BLE direction finding, UWB, Wi-Fi round-trip time), criteria for this use case, a comparison matrix, a relation section to AD-2 and `POSITIONING_DECISION.md`, a list of what would have to be found or measured before anyone could decide (not claimed), and a reference table.
- Every factual statement carries an evidence tag: a reference id `R<n>` that resolves to a source already present in the repository (with the repository file where the reader can find it), or `source needed`. No web research is part of this change; where the repository has no source, the cell says `source needed`. No figure is invented, rounded up or converted.
- New dependency-free checker `scripts/docs/check-technology-study.mjs` with tests (`node:test`): banner present, comparison matrix cells tagged, reference ids resolve and are used, reference files exist, figures carry a tag, no measurement claim, no price, no purchase wording, `AD-2` and `POSITIONING_DECISION.md` named.
- One line in `docs/engineering/STATUS.md` ("Research:" list) linking the study.
- No product code, no API, no migration, no workflow change, no new dependency.

## Capabilities

### New Capabilities

- `positioning-technology-study`: a literature-based comparison of positioning technologies whose every statement is traceable to a repository source or marked `source needed`, with no measurement claim, no purchase and no change of the decision in AD-2.

### Modified Capabilities

- None.

## Impact

- Files: new `docs/engineering/research/positioning-technologies-comparison.md`, `scripts/docs/check-technology-study.mjs`, `scripts/docs/check-technology-study.test.mjs`; one line in `docs/engineering/STATUS.md`.
- Lane: `docs` (defined by EP-30, `fix-engineering-doc-drift`; this change does not redefine it). One writing change at a time in the lane. `scripts/docs/` is created by EP-30 as well: this change only adds its own two files with distinct names and does not edit EP-30 files (`check-doc-references.mjs`, `doc-reference-check.json`, `docs-check.yaml`). If EP-30 is not merged yet, the implementer creates the directory and nothing else.
- Dependencies: none hard. Soft: EP-30 (same lane and directory), EP-09 (the benchmark is the place where any technology claim would later be tested; the study only names it).
- Cloud class 1 (Linux, Node only). A `(Mensch: ...)` task covers closing `source needed` gaps by someone with literature access.
- Team decisions: none added. Whether the study should change the "Rejected for now" line of AD-2 is a question for the team in `design.md`, not decided here.
- NOT in the change: any web search or new citation outside the repository; any measurement, any statement that the team measured something; any hardware purchase, price, vendor or quote; changes to AD-2, `POSITIONING_DECISION.md`, the positioning strategy flag or any code; Android (Wi-Fi RTT is discussed only as a technology, no Android work is planned); wiring the checker into CI (open question).
