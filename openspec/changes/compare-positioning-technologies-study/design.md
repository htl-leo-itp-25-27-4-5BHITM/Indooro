## Context

The program is iPhone only (no Android), uses iBeacons read through CoreLocation at about 1 Hz with averaged RSSI (`positioning-methods.md` section 1.1, `ble-signal-literature.md` table 1.6), has a decision that the grid Bayes filter is a candidate only (AD-2 and its amendment), and a decision rule for enabling a new estimator on real recordings (`docs/pilot-readiness/hardware/POSITIONING_DECISION.md`). Other technologies were never compared in writing. The repository holds literature notes with an evidence legend (`[V]`, `[S]`, `[B]`, `[U]` in `positioning-methods.md`; `yes`, `abstract`, `secondary`, `own` in `ble-signal-literature.md`). Web search is not available to the implementer of this change, so the study can only reuse what the notes already cite.

Verified in this worktree: `docs/engineering/research/` contains `positioning-methods.md`, `ble-signal-literature.md`, `ble-datasets.md` and `beacon-signal/`; `scripts/docs/` does not exist yet (EP-30 creates it); `docs/engineering/STATUS.md` line 8 lists the research documents; AD-2 "Rejected for now" is at `ARCHITECTURE-DECISIONS.md` line 140.

## Goals / Non-Goals

**Goals:**
- One readable document: four technologies, one set of criteria, one matrix, every cell either traceable or `source needed`.
- A mechanical check so the document cannot drift into invented numbers, measurement claims or purchase advice when edited later.
- Honest gap list: what is missing and what kind of evidence would close it.

**Non-Goals:**
- New literature search, new citations, new numbers. Measurements. Prices, vendors, purchase recommendations.
- A recommendation to switch technology. The study may say which gaps exist; it does not decide.
- Changing AD-2, `POSITIONING_DECISION.md`, strategies, flags or code.

## Decisions

### 1. Document location and language

`docs/engineering/research/positioning-technologies-comparison.md`, English (like `positioning-methods.md`). Alternative: `docs/pilot-readiness/hardware/`. Rejected: that folder holds operating documents for the test room; this is program research next to the other literature notes. `docs/engineering/**` is excluded from the EP-30 reference checker by its design, so the two checks do not overlap.

### 2. Structure (fixed headings, checked by the script)

1. `# Positioning technologies compared for Indooro` and directly below it the banner line `Status: literature study. No measurements, no purchase, no decision.`
2. `## 1. Question and scope` (use case constraints, stated as program scope; `positioning-methods.md` section 6 "Constraints" is the author's reasoning, not cited evidence, so it gets no reference id).
3. `## 2. Evidence rules` (tags: `[R<n>]` or `[source needed]`; what `source needed` means; the repository notes' own legends are reproduced in one line each, not merged).
4. `## 3. Candidates` (one short subsection per technology: what it is in one sentence only where a repository source states it, otherwise `[source needed]`).
5. `## 4. Criteria` (iPhone support, accuracy reported in literature, infrastructure per store, setup and calibration effort, device heterogeneity, body and shelf effects, power, cost class without prices, privacy, fit with 1 Hz averaged RSSI). Criteria come from the questions the repository already asks (`positioning-methods.md` table columns, AD-2 reasons).
6. `## 5. Comparison matrix` (rows = criteria, columns = the four technologies).
7. `## 6. Relation to AD-2 and the decision rule` (what the study may and may not conclude).
8. `## 7. Gaps and what would close them` (list; each gap names the kind of evidence, never a result).
9. `## 8. References` (table: id, citation as given in the repository note, repository file and section where it is cited, evidence status as written there).

### 3. Evidence tags

Matrix cells and figure lines end with `[R3]` or `[R3, R7]` or `[source needed]`. `R<n>` resolves in section 8 to a source that a repository file already cites (the file is named in column "Found in" and must exist). The tag does not upgrade evidence: column "Status in repo note" copies the note's own status (for example `abstract`, `secondary`, `[S]`, `[B]`). A statement whose only repository source is `[B]` (background of the note's author) or `[U]` is tagged `source needed`, not with a reference id.
Alternative: copy figures without tags into prose. Rejected: it is exactly how an untraceable number enters.

### 4. What the repository can say per technology (planned content, the implementer re-verifies each line)

| Technology | Repository sources | Expected state of the matrix |
|---|---|---|
| BLE RSSI | `positioning-methods.md` sections 1, 2, 3, 5; `ble-signal-literature.md` tables 1.1-1.7; `ble-datasets.md`; `beacon-signal/RESULTS.md` (simulated, labelled so) | Most cells traceable. Figures: dense BLE fingerprinting below 2.6 m at 95 % (1 beacon per 30 m2) and below 4.8 m (1 per 100 m2), Faragher and Harle 2015, abstract level; shop-floor multilateration at baseline level (arXiv 2610.22680, abstract level, single author). |
| BLE direction finding (AoA/AoD) | none | Every cell `source needed`, except the iPhone cell if a repository source on CoreBluetooth/CoreLocation limits exists: `positioning-methods.md` section 1.2 says iBeacon frames are not delivered to CoreBluetooth and gives no statement on direction finding, so also `source needed`. |
| UWB | AD-2 "Rejected for now"; `add-simulation-lab-core/design.md` line 24; `positioning-methods.md` section 1.3 (`[B]`, unverified) | Decision status cell traceable (it is a repository decision, cite the file); technical cells `source needed`. |
| Wi-Fi round-trip time | none | `source needed`. The only Wi-Fi evidence is fingerprinting (below 8.5 m at 95 %, same area as the BLE figures; drift over 44 days, `[S]`), which is a different method and is labelled so, not entered as RTT. |

The expected outcome is a document with few traceable cells outside BLE RSSI. That is the finding, stated plainly in section 7.

### 5. Checker `scripts/docs/check-technology-study.mjs`

Pure Node built-ins. `checkStudy(text, {repoRoot})` returns a sorted list of findings `{line, code, detail}`; the CLI prints `<file>:<line>: <CODE> <detail>`, exit 0 clean, 1 findings, 2 usage or unreadable file. Rules:

- `MISSING_BANNER`: second non-empty line is not exactly `Status: literature study. No measurements, no purchase, no decision.`
- `MISSING_SECTION`: the eight headings of decision 2 are not all present in order.
- `UNTAGGED_CELL`: in section 5 every body cell of the four technology columns must end with `[R<n>(, R<n>)*]` or `[source needed]`.
- `UNKNOWN_REF`: a used `R<n>` is not defined in section 8. `UNUSED_REF`: defined but never used. `DUPLICATE_REF`.
- `REF_FILE_MISSING`: the "Found in" path of a reference does not exist under the repository root (backticked path, suffix after a space or `#` ignored).
- `UNTAGGED_FIGURE`: outside sections 2 and 8, a line that contains a number followed by a unit (`m`, `cm`, `dB`, `dBm`, `Hz`, `GHz`, `MHz`, `ms`, `s`, `%`, `m2`) must carry a tag. Code spans and the banner are not figures.
- `MEASUREMENT_CLAIM`: phrases such as "we measured", "our measurements", "measured by the team", "our field test" (case-insensitive).
- `PURCHASE_OR_PRICE`: a currency amount (`€`, `$`, `EUR`, `USD` next to a number), or the verbs buy, purchase, order, procure followed by a hardware noun (anchor, tag, beacon, module, device).
- `MISSING_ANCHOR_REFERENCE`: the text must contain `AD-2` and `POSITIONING_DECISION.md`.

Alternative: no checker, review only. Rejected: the failure mode (an untraceable number added later) is exactly what a reviewer misses. Alternative: extend EP-30's `check-doc-references.mjs`. Rejected: that checker is configured for living operating documents and excludes `docs/engineering/**`; two checkers with separate concerns stay simple.

### 6. Relation to AD-2 and the decision rule (text the study must contain, in the implementer's words)

- AD-2 concerns the estimator behind the strategy interface (trilateration, gridBayes, weighted centroid); the study concerns the radio technology under it. A different technology would be new scope, not an estimator swap.
- UWB is "Rejected for now" in the decision log. The study neither confirms nor overturns that; it lists what is missing to revisit it.
- `POSITIONING_DECISION.md` governs enabling an estimator on real recordings; no sentence of the study may be read as satisfying or replacing that rule.

## Risks / Trade-offs

- Most cells outside BLE RSSI are `source needed`; readers may find the table thin. Accepted: honest, and section 7 says what to look for.
- A `source needed` gap can be closed by someone who later adds a citation; the checker then demands a reference row with an existing repository file, which a new web source does not have. Mitigation: the implementer's task 6.1 (human) first adds the source to a literature note under `docs/engineering/research/` (the note is the repository source), then cites it.
- Unit regex heuristics produce false positives (for example "s" in "3 s"). They are acceptable because the fix is one tag.

## Migration

None. New files only; one added line in `docs/engineering/STATUS.md`.

## Open questions for the team

1. Should the checker run in CI (`docs-check.yaml` after EP-30)? Not decided here; it runs locally and in the task list.
2. After the gaps are closed, should the "Rejected for now" line in AD-2 be revisited? That is an AD change and a team decision.
3. Who closes `source needed` gaps (needs literature access, which the routine does not have)?
4. Should a German summary exist, like `ble-signal-literature.md`?
