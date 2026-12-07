## ADDED Requirements

### Requirement: The study compares four candidate technologies for the Indooro use case
The document `docs/engineering/research/positioning-technologies-comparison.md` SHALL exist, SHALL start (second non-empty line) with the banner `Status: literature study. No measurements, no purchase, no decision.`, and SHALL contain, in this order, the sections "1. Question and scope", "2. Evidence rules", "3. Candidates", "4. Criteria", "5. Comparison matrix", "6. Relation to AD-2 and the decision rule", "7. Gaps and what would close them" and "8. References". The candidates SHALL be BLE RSSI, BLE direction finding, UWB and Wi-Fi round-trip time. The matrix SHALL have one row per criterion and one column per candidate.

#### Scenario: Complete study passes
- **GIVEN** a study with the banner, the eight sections in order and a matrix with four candidate columns
- **WHEN** `node scripts/docs/check-technology-study.mjs docs/engineering/research/positioning-technologies-comparison.md` runs
- **THEN** it prints nothing and exits with code 0

#### Scenario: Missing section
- **GIVEN** a study without the section "7. Gaps and what would close them"
- **WHEN** the checker runs
- **THEN** it prints `<file>:<line>: MISSING_SECTION 7. Gaps and what would close them` and exits with code 1

#### Scenario: Missing banner
- **GIVEN** a study whose second non-empty line is not the banner
- **WHEN** the checker runs
- **THEN** it prints `MISSING_BANNER` and exits with code 1

### Requirement: Every matrix cell is traceable to a repository source or marked source needed
Each body cell of a candidate column in the comparison matrix SHALL end with an evidence tag, either `[R<n>]` (several ids separated by `, `) or `[source needed]`. Every used `R<n>` SHALL be defined exactly once in section "8. References" with a citation, the repository file in which the source is cited (a path in backticks that exists) and the evidence status as written in that file. Every defined `R<n>` SHALL be used at least once. A statement whose only repository support is background knowledge or unverified material SHALL be tagged `[source needed]`.

#### Scenario: Untagged cell
- **GIVEN** a matrix cell "about 1 m accuracy" without a tag
- **WHEN** the checker runs
- **THEN** it prints `<file>:<line>: UNTAGGED_CELL` for that cell and exits with code 1

#### Scenario: Reference id not defined
- **GIVEN** a cell tagged `[R9]` while section 8 defines only `R1` to `R5`
- **WHEN** the checker runs
- **THEN** it prints `UNKNOWN_REF R9` and exits with code 1

#### Scenario: Reference defined but unused or duplicated
- **GIVEN** section 8 defines `R4` that no tag uses, and defines `R2` twice
- **WHEN** the checker runs
- **THEN** it prints `UNUSED_REF R4` and `DUPLICATE_REF R2` and exits with code 1

#### Scenario: Cited repository file does not exist
- **GIVEN** a reference whose "Found in" path is `docs/engineering/research/gone.md`, which does not exist
- **WHEN** the checker runs
- **THEN** it prints `REF_FILE_MISSING docs/engineering/research/gone.md` and exits with code 1

#### Scenario: Gap stays a gap
- **GIVEN** the repository has no source on BLE direction finding or Wi-Fi round-trip time
- **WHEN** the study is written
- **THEN** every technical cell of those two columns ends with `[source needed]` and no number appears in them

### Requirement: Figures carry a tag and no figure is invented
Outside sections 2 and 8, every line that contains a number followed by a unit (m, cm, dB, dBm, Hz, GHz, MHz, ms, s, %, m2) SHALL contain an evidence tag. A figure SHALL be copied from the repository note with the condition under which it was reported (density, environment, method) and its evidence status; it SHALL NOT be rounded to a better value, converted into a claim about Indooro, or combined across rows.

#### Scenario: Untagged figure
- **GIVEN** a line "UWB reaches 0.3 m" without a tag
- **WHEN** the checker runs
- **THEN** it prints `<file>:<line>: UNTAGGED_FIGURE` and exits with code 1

#### Scenario: Figure with condition and tag
- **GIVEN** the line "Fingerprinting with one beacon per 30 m2: below 2.6 m at the 95th percentile, abstract level, office testbed [R1]"
- **WHEN** the checker runs
- **THEN** no finding is printed for that line

### Requirement: The study claims no measurement, no price and no purchase
The study SHALL NOT state or imply that the team measured anything (phrases such as "we measured", "our measurements", "measured by the team", "our field test"), SHALL NOT contain a currency amount, and SHALL NOT recommend buying, ordering or procuring hardware. Cost SHALL be discussed only as a class (for example "needs additional infrastructure per store") with a tag.

#### Scenario: Measurement claim
- **GIVEN** the sentence "We measured 4 m error with UWB tags in the test room"
- **WHEN** the checker runs
- **THEN** it prints `MEASUREMENT_CLAIM` for that line and exits with code 1

#### Scenario: Price or purchase wording
- **GIVEN** the sentence "Buy UWB anchors for 50 EUR each"
- **WHEN** the checker runs
- **THEN** it prints `PURCHASE_OR_PRICE` for that line and exits with code 1

### Requirement: The study respects AD-2 and the positioning decision rule
The study SHALL name `AD-2` and `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`, SHALL state that it does not change AD-2, the "Rejected for now" list or the decision rule, and SHALL state that nothing in it replaces the benchmark and real-recording evidence that AD-2 requires before a default changes. The change SHALL NOT edit `docs/engineering/ARCHITECTURE-DECISIONS.md`, `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`, or any product code.

#### Scenario: Study without reference to the decision
- **GIVEN** a study that names neither `AD-2` nor `POSITIONING_DECISION.md`
- **WHEN** the checker runs
- **THEN** it prints `MISSING_ANCHOR_REFERENCE` and exits with code 1

#### Scenario: Decision documents untouched
- **GIVEN** the implementation of this change is complete
- **WHEN** `git diff --name-only <base>...HEAD` is listed
- **THEN** it contains neither `docs/engineering/ARCHITECTURE-DECISIONS.md` nor `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` nor a path under `swift/`, `backend/`, `admin-ui/` or `tools/`

### Requirement: The checker is deterministic and fails closed
`scripts/docs/check-technology-study.mjs` SHALL use only Node built-in modules, SHALL print findings sorted by line and code, and SHALL exit with code 0 when clean, 1 with findings, 2 when the file argument is missing or unreadable.

#### Scenario: Missing argument
- **GIVEN** the checker is started without a file argument
- **WHEN** it runs
- **THEN** it prints a usage line to stderr and exits with code 2

#### Scenario: Same input, same output
- **GIVEN** a study with several findings
- **WHEN** the checker runs twice
- **THEN** both outputs are identical
