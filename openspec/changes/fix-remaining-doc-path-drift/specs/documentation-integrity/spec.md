## ADDED Requirements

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
