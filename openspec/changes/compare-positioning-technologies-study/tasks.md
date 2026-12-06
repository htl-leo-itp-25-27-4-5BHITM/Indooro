## 0. Preconditions

- [x] 0.1 Branch `eng/compare-positioning-technologies-study` from `eng/integration`. Record: `node -v` (22.x), `ls scripts/docs 2>&1` (exists only if EP-30 is merged), `git status -sb`. No writing change of lane `docs` may be in progress (`grep -n "lane: docs" docs/engineering/backlog.yaml` and check statuses).
- [x] 0.2 Re-verify the sources the study will cite, one by one, and note the section and the evidence status as written there: `grep -n "Nearby Interaction" docs/engineering/research/positioning-methods.md`, `grep -n "Rejected for now" -A2 docs/engineering/ARCHITECTURE-DECISIONS.md`, `grep -n "UWB" openspec/changes/add-simulation-lab-core/design.md`, `grep -n "8.5 m\|2.6 m\|4.8 m" docs/engineering/research/ble-signal-literature.md`, `grep -n "Faragher" docs/engineering/research/positioning-methods.md`, `grep -n "2610.22680\|2504.09905" docs/engineering/research/positioning-methods.md`, `grep -n "44-day\|44 day" docs/engineering/research/positioning-methods.md`.
- [x] 0.3 Confirm the gaps: `grep -rniE "angle of arrival|direction finding|\baoa\b|\baod\b|round.trip|wi-?fi rtt|802.11mc|channel sounding" docs openspec --include=*.md -l | grep -v "openspec/changes/compare-positioning-technologies-study"`. A new hit is a repository source: read it and use it; no hit means the column stays `source needed`.
- [x] 0.4 Do not use web search or external knowledge for any cell. A statement without a repository source is `[source needed]`.

## 1. Checker tests first

- [x] 1.1 Create `scripts/docs/check-technology-study.test.mjs` (`node:test`, `node:assert/strict`) calling `checkStudy(text, {repoRoot})` with fixture strings and a temporary repository root from `fs.mkdtempSync(path.join(os.tmpdir(), "study-"))` containing the files that the fixture references. One test per scenario of the spec: complete study clean, missing section, missing banner, untagged cell, unknown ref, unused ref, duplicate ref, missing reference file, untagged figure, tagged figure with condition, measurement claim, price and purchase wording (`50 EUR`, `$20`, `€5`, "buy UWB anchors", "purchase tags"), missing anchor reference, determinism (two runs `assert.deepEqual`), CLI exit codes 0, 1, 2 through `child_process.spawnSync(process.execPath, [script, ...])`.
- [x] 1.2 Add negative controls: a figure inside section 8 or section 2 is not flagged; a number inside a code span or inside the banner is not flagged; "5 Hz" in a tagged line is clean; the word "order" in "in this order" is not a purchase finding (verb must be followed by a hardware noun).

## 2. Checker implementation

- [x] 2.1 Create `scripts/docs/check-technology-study.mjs`: exports `checkStudy`, CLI guarded by `import.meta.url === pathToFileURL(process.argv[1]).href`; repository root = walk up from the file argument to the directory containing `.git`, or `--root <dir>`. Built-in modules only. Output per design decision 5 (`<file>:<line>: <CODE> <detail>`), sorted by line then code.
- [x] 2.2 Run `node --test scripts/docs/check-technology-study.test.mjs` until green. Do not edit `scripts/docs/check-doc-references.mjs`, `doc-reference-check.json` or `.github/workflows/docs-check.yaml` (EP-30 files).

## 3. Write the study

- [ ] 3.1 Create `docs/engineering/research/positioning-technologies-comparison.md` with the title, the banner line and the eight sections of design decision 2. Section 1 restates the constraints (iOS only, about 1 Hz averaged RSSI, 6-10 m spacing, no survey, 1 m grid). `positioning-methods.md` section 6 is headed "author's reasoning, NOT cited evidence", so it is named as the scope statement of the program, not given a reference id; any figure there is tagged `[source needed]` unless section 1.1 or `ble-signal-literature.md` table 1.6 carries it.
- [ ] 3.2 Section 8 first: one row per source actually used, columns id, citation as written in the repository note, `Found in` (backticked existing path plus section), `Status in repo note` copied verbatim (`abstract`, `secondary`, `[S]`, `[V]`, `yes`, ...). Sources `[B]` or `[U]` in the note do not get a row; their statements are `[source needed]`.
- [ ] 3.3 Sections 3 to 5: fill the matrix from section 8 only. BLE RSSI column from the BLE notes; UWB decision-status cell from AD-2 (cite `docs/engineering/ARCHITECTURE-DECISIONS.md`); BLE direction finding and Wi-Fi round-trip time columns `[source needed]` unless task 0.3 found a repository source. Wi-Fi fingerprinting figures, if used, are labelled "Wi-Fi fingerprinting, not round-trip time" in the cell.
- [ ] 3.4 Section 6: the AD-2 relation text of design decision 6 (estimator versus radio technology, UWB "Rejected for now" neither confirmed nor overturned, no replacement of `POSITIONING_DECISION.md` or of the benchmark and real-recording evidence). Name `AD-2` and `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`.
- [ ] 3.5 Section 7: list each gap with the kind of evidence that would close it (peer-reviewed or vendor documentation read in full, an Apple platform statement on iPhone support, a measurement protocol the team would run). No result, no number, no price, no vendor.
- [ ] 3.6 Add the link in `docs/engineering/STATUS.md` line 8 ("Research:" list): `research/positioning-technologies-comparison.md`. One line, no other edit in that file.

## 4. Verify the study

- [ ] 4.1 `node scripts/docs/check-technology-study.mjs docs/engineering/research/positioning-technologies-comparison.md; echo $?` prints nothing and `0`.
- [ ] 4.2 Mutation check in a scratch copy under the session scratchpad: remove one tag, add "we measured", add "50 EUR", delete the section 7 heading; each gives exit 1 with the matching code. The repository file stays unchanged (`git diff --stat`).
- [ ] 4.3 Manual read-through against the sources: for every `R<n>`, open the "Found in" file and confirm the figure, the condition and the status word are the same as in the study. Fix the study, not the source note.

## 5. Final verification

- [ ] 5.1 `node --test scripts/docs/check-technology-study.test.mjs` passes.
- [ ] 5.2 `git diff --name-only origin/eng/integration...HEAD` lists only the study, the two scripts, the one line in `docs/engineering/STATUS.md`, and this change's OpenSpec files and backlog entries. It contains no path under `swift/`, `backend/`, `admin-ui/`, `tools/`, and neither `ARCHITECTURE-DECISIONS.md` nor `POSITIONING_DECISION.md`.
- [ ] 5.3 `grep -nEi "we measured|our measurement|[$€]\s?[0-9]|[0-9]\s?(EUR|USD)" docs/engineering/research/positioning-technologies-comparison.md` prints nothing.
- [ ] 5.4 `npx -y @fission-ai/openspec@1.3.1 validate compare-positioning-technologies-study --strict` passes.
- [ ] 5.5 Update `docs/engineering/backlog.yaml` (status) and tick the completed boxes; open the PR against `eng/integration` listing the number of `[source needed]` cells per column under "Deviations".

## 6. Human follow-up (not run by the routine)

- [ ] 6.1 (Mensch: literature access) Close `source needed` cells: read the primary sources, add them first to a literature note under `docs/engineering/research/` with their evidence status, then add a reference row and tag in the study. A cell may only change from `source needed` to a tag together with such a note.
- [ ] 6.2 (Mensch: team) Decide the open questions of `design.md` (CI wiring, whether AD-2 "Rejected for now" is revisited, owner of the gaps, German summary).
