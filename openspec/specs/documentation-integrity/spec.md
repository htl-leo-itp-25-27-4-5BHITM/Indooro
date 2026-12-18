# documentation-integrity Specification

## Purpose
Defines the check that living documents name only existing repository paths and links, its configuration `scripts/docs/doc-reference-check.json`, the exception rules and the docs workflow. Implemented in `scripts/docs/check-doc-references.mjs` and `.github/workflows/docs-check.yaml`.
## Requirements
### Requirement: Living documents reference only existing repository paths
Every document selected by the `include` list of `scripts/docs/doc-reference-check.json` SHALL name only repository paths that exist. A backticked token counts as a repository path when it contains `/`, starts with the name of a top-level directory of the repository, and contains none of `*`, `?`, `<`, `>`, `{`, `}`, `$`, `|`, `…` or a space. A suffix `:<line>`, `:<line>-<line>` or `::<symbol>` SHALL be ignored. The token SHALL be resolved against the repository root, then against the directory of the document and each of its ancestor directories up to the repository root; it exists when any of them exists.

#### Scenario: Moved file is named with its old path
- **GIVEN** a living document that contains `scripts/check-bundle-budget.mjs` while only `admin-ui/scripts/check-bundle-budget.mjs` exists
- **WHEN** `node scripts/docs/check-doc-references.mjs` runs
- **THEN** it prints `<doc>:<line>: MISSING_PATH scripts/check-bundle-budget.mjs` and exits with code 1

#### Scenario: Relative reference inside the documented folder
- **GIVEN** `docs/pilot-readiness/operations/SESSION_RUN_SHEET.md` contains `kit/testprotokoll.md` and `docs/pilot-readiness/kit/testprotokoll.md` exists
- **WHEN** the checker runs
- **THEN** the token resolves through the ancestor directory `docs/pilot-readiness` and no finding is printed

#### Scenario: Line and symbol suffixes
- **GIVEN** a document contains `admin-ui/src/BeaconsPage.tsx:166` and `tools/sim-lab/indooro_sim/layout.py::_aisle_labels` and both files exist
- **WHEN** the checker runs
- **THEN** no finding is printed for either token

#### Scenario: Placeholders, globs and code fences are skipped
- **GIVEN** a document contains `docs/pilot-readiness/evidence/…`, `docs/**/*.md` and a fenced code block that names `backend/does/not/exist.java`
- **WHEN** the checker runs
- **THEN** no finding is printed for them

### Requirement: Markdown links in living documents resolve
Every Markdown link `[text](target)` in an included document, other than `http:`, `https:`, `mailto:` and pure `#fragment` targets, SHALL resolve to an existing file or directory relative to the document after removing a `#fragment`.

#### Scenario: Broken relative link
- **GIVEN** an included document contains `[Plan](../hardware/GONE.md)` and the file does not exist
- **WHEN** the checker runs
- **THEN** it prints `<doc>:<line>: BROKEN_LINK ../hardware/GONE.md` and exits with code 1

#### Scenario: External link and anchor
- **GIVEN** a document contains `[a](https://example.org/x)` and `[b](#abschnitt)`
- **WHEN** the checker runs
- **THEN** no finding is printed and no network access happens

### Requirement: Exceptions are explicit, justified and cannot rot
The configuration SHALL list tokens that are not paths in `allow` entries `{doc, token, reason}` and documents that are excluded in `exclude` entries `{glob, reason}`; both `reason` fields SHALL be non-empty. The checker SHALL report an `allow` entry that matches no token in its document as `STALE_ALLOW` and SHALL exit with code 1. It SHALL exit with code 2 when the configuration is invalid JSON, lacks a required key, has an entry without reason, or has an `include` glob that matches no file.

#### Scenario: Allowed branch name
- **GIVEN** an `allow` entry for `docs/engineering/FACTS.md` and token `docs/engineering-program` with a reason, and that token appears in the document
- **WHEN** the checker runs
- **THEN** no finding is printed for that token

#### Scenario: Allow entry no longer needed
- **GIVEN** an `allow` entry whose token no longer appears in its document
- **WHEN** the checker runs
- **THEN** it prints `STALE_ALLOW <doc> <token>` and exits with code 1

#### Scenario: Entry without reason
- **GIVEN** an `allow` entry with an empty `reason`
- **WHEN** the checker runs
- **THEN** it prints a configuration error and exits with code 2 without scanning documents

### Requirement: Check output is deterministic and offline
The checker SHALL use only Node.js built-in modules, SHALL NOT access the network, and SHALL print findings sorted by document path, line number and token, one per line, so that two runs on the same tree produce byte-identical output.

#### Scenario: Two runs on the same tree
- **GIVEN** a tree with three findings in two documents
- **WHEN** the checker runs twice
- **THEN** both outputs are identical and sorted by document, line and token

### Requirement: Pull requests that change documentation run the check
The workflow `.github/workflows/docs-check.yaml` SHALL run `node --test scripts/docs/` and `node scripts/docs/check-doc-references.mjs` on pull requests to `main` and `eng/integration` that change `docs/**`, `tools/beacon-lab/docs/**`, `scripts/docs/**`, any `README.md` selected by the include list, or the workflow file, with read-only repository permission and no secrets.

#### Scenario: Pull request breaks a path
- **GIVEN** a pull request that renames `docs/pilot-readiness/hardware/PLANNER.md` without updating the documents that name it
- **WHEN** the workflow runs
- **THEN** the job fails and its log lists each document, line and token

### Requirement: Known contradictions stay fixed
The following statements SHALL NOT appear in the living documents, and the stated replacements SHALL: `STORE_DATA_ENTRY.md` SHALL NOT say that `BEACON_STANDARD.md` does not exist; `kit/spar-markt/README.md` SHALL NOT say that beacons can only be assigned one by one; `IOS_INTEGRATION_SPEC.md` SHALL NOT say that the app implementation is a future pull request; `TESTING.md` SHALL NOT contain a fixed number of tests or test files.

#### Scenario: Regression of a fixed sentence
- **GIVEN** the documents after this change
- **WHEN** `node --test scripts/docs/` runs the test `known-contradictions.test.mjs`
- **THEN** it passes, and it fails when any of the four phrases listed in the test reappears

### Requirement: Snapshot documents are marked and excluded, not allowed token by token
A document that is a dated snapshot of an earlier state SHALL carry a banner in its first ten lines that says it is history and names where the current state lives, and the reference check configuration SHALL list it in `exclude` with a reason instead of listing its dead tokens in `allow`. An `allow` entry SHALL NOT be used for a path that is wrong in a living document.

#### Scenario: Runbook snapshot
- **GIVEN** `docs/RUNBOOK.md` with the banner and an `exclude` entry with a non-empty reason
- **WHEN** `node scripts/docs/check-doc-references.mjs` runs
- **THEN** it prints nothing and exits 0, and `scripts/docs/doc-reference-check.json` has no `allow` entry whose `doc` is `docs/RUNBOOK.md`

#### Scenario: Wrong path hidden by an allow entry
- **GIVEN** `scripts/pilot-data/README.md` names `demoproducts.ndjson` at the repository root
- **WHEN** the checker runs
- **THEN** no finding is printed and the configuration has no `allow` entry for `backend/indooro_server/demoproducts.ndjson`

### Requirement: All living entry points are covered by the reference check
The `include` list SHALL cover the root documents `README.md`, `HANDOFF.md`, `DEPLOYMENT.md`, the folder READMEs `recording/README.md` and `pilot-showcase/README.md`, `docs/admin-rebuild/*.md` and `tools/sim-lab/docs/*.md`, and the check SHALL report no finding for them except entries in `allow` that name generated or git-ignored output with a reason.

> **Status 2026-12-12 — OPEN DECISION:** the check passes, but it verifies paths only. `DEPLOYMENT.md` (dated 2026-04-08, names image `a47c5e6` as live, live is `340d234`) and `HANDOFF.md` (describes the finished iOS map task) are listed as living entry points and contain outdated facts. Decide per file: update it, or mark it as a snapshot with a banner and move it to `exclude`. `docs/RUNBOOK.md` carries the snapshot banner but its later sections 6 and 7 contain current content. Tracked: none.

#### Scenario: Abbreviated path in an entry document
- **GIVEN** `HANDOFF.md` names `backend/.../META-INF/resources/`
- **WHEN** the checker runs with the widened `include` list
- **THEN** it prints `HANDOFF.md:30: MISSING_PATH backend/.../META-INF/resources/` and exits 1, and after the fix (full path) it prints nothing

#### Scenario: Generated output
- **GIVEN** `tools/sim-lab/docs/BENCHMARK.md` names `tools/sim-lab/.work`, which `.gitignore` lists
- **WHEN** the checker runs
- **THEN** no finding is printed because an `allow` entry with a reason names the ignore rule

#### Scenario: Dated verification report
- **GIVEN** `docs/admin-rebuild/VERIFICATION_REPORT.md` (header "Stand: 2026-10-16") names `backend/.../resources/admin/`
- **WHEN** the checker runs
- **THEN** no finding is printed because the file is listed in `exclude` with a reason and its text is unchanged

