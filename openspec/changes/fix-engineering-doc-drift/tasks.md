## 0. Preconditions

- [x] 0.1 Branch `eng/fix-engineering-doc-drift` from `eng/integration`. Record the baseline: `node -v` (22.x), `ls scripts/docs` (must not exist yet), `git ls-files docs tools/beacon-lab/docs | grep -c '\.md$'`.
- [x] 0.2 Re-verify the evidence of `proposal.md` one by one (a document may have been fixed meanwhile): `grep -n "existiert noch nicht" docs/pilot-readiness/operations/STORE_DATA_ENTRY.md`, `grep -n "einzeln" docs/pilot-readiness/kit/spar-markt/README.md`, `grep -n "separaten PR" tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md`, `grep -n "521\|23 Tests" tools/beacon-lab/docs/TESTING.md`, `ls openspec/changes/archive | grep -E "placement-planner|compare-positioning|pilot-study-mode|recording-metadata"`. Drop an item from the list below if it is already fixed.

## 1. Checker, tests first

- [x] 1.1 Create `scripts/docs/check-doc-references.test.mjs` (`node:test`, `node:assert/strict`) with fixture trees written into `fs.mkdtempSync(os.tmpdir())` and the checker's exported function `checkRepo(rootDir, config)` returning `{findings, configError}`. One test per scenario of the delta spec: moved file, relative reference through an ancestor directory, `:line` and `::symbol` suffixes, placeholders/globs/code fences skipped, broken link, external link and anchor, allow entry, `STALE_ALLOW`, empty reason (configError), `include` glob without match (configError), deterministic order (two runs, `assert.deepEqual`).
- [x] 1.2 Implement `scripts/docs/check-doc-references.mjs`: exports `checkRepo`, CLI entry (`process.argv[1]` check) reads `scripts/docs/doc-reference-check.json` from the repository root (found by walking up to the directory that contains `.git`), prints findings per design decision 4, exit codes 0, 1, 2. Built-in modules only (`node:fs`, `node:path`, `node:url`); own glob converter for `**` and `*`; skip `.git`, `node_modules`, `target`. Make `node --test scripts/docs/` pass.
- [x] 1.3 Create `scripts/docs/doc-reference-check.json` with `include` (design decision 1), empty `exclude` and `allow` first. Run `node scripts/docs/check-doc-references.mjs > /tmp/first-run.txt` (scratch location is fine); the expected result is a list of findings that includes at least the defects named in the proposal.

## 2. Fix the documents

- [x] 2.1 `docs/pilot-readiness/operations/STORE_DATA_ENTRY.md` (lines 76 and 302): remove the claim that `BEACON_STANDARD.md` does not exist (design decision 5). Read `docs/pilot-readiness/hardware/BEACON_STANDARD.md` first; keep a to-do only for what it still marks open.
- [x] 2.2 Fix `docs/pilot-readiness/kit/spar-markt/README.md` line 15, `tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md` header, `tools/beacon-lab/docs/TESTING.md` lines 7-8 (commands instead of numbers; check `grep -n '"test' tools/beacon-lab/package.json`), `docs/ui-quality-gates.md` line 95 (`admin-ui/scripts/…`, `pilot-showcase/scripts/…`), `docs/PROJECT_HANDOVER.md` line 55 and `docs/v1-production-history.md` line 11 (`indooro-motion/scripts/generate-audio.mjs`).
- [x] 2.3 Fix archived-change paths and moved files: `docs/pilot-readiness/hardware/{BEACON_STANDARD.md (line 67), CHECKLIST_GROSSER_RAUM.md, POSITIONING_DECISION.md (line 9), PARAMETER_ANALYSIS.md (path of `StabilizedNavigationConfig.swift`; re-check the quoted line numbers `:32`, `:33`, `:47`, `:48` against the file and state in the document that they refer to the older branch if they differ)}`, `docs/pilot-readiness/evaluation/METHOD.md` line 48, `docs/pilot-readiness/kit/testprotokoll.md`. Use `openspec/changes/archive/<date>-<id>/`.
- [x] 2.4 Add the snapshot banner to `docs/pilot-readiness/team/STATUS.md` (design decision 5).
- [x] 2.5 Triage the remaining findings of `node scripts/docs/check-doc-references.mjs`: fix the document when the path is wrong; add an `allow` entry `{doc, token, reason}` for non-paths (git-ignored `api-tests/httpyac/.env`, branch names); add an `exclude` entry `{glob, reason}` only for dated historical records (design decision 1). Do not exclude a living operations or hardware document.
- [x] 2.6 Do not edit `openspec/changes/add-store-scoped-catalog/` (existing change of other people), `tools/beacon-lab/package.json` (EP-11 owns `generate:samples`) or any file outside `docs/`, `tools/beacon-lab/docs/`, `scripts/docs/`, `.github/workflows/docs-check.yaml`.

## 3. Regression test for the known contradictions

- [x] 3.1 Create `scripts/docs/known-contradictions.test.mjs`: reads the four documents and asserts the absence of the phrases "existiert noch nicht" (in `STORE_DATA_ENTRY.md` near `BEACON_STANDARD`), "aber einzeln" (spar-markt README), "separaten PR" (`IOS_INTEGRATION_SPEC.md`) and the regexes `/\d+ Tests in \d+ Dateien/` and `/\*\*\d+ Tests\*\*/` (`TESTING.md`). Run `node --test scripts/docs/`.

## 4. Workflow

- [x] 4.1 Create `.github/workflows/docs-check.yaml` after the pattern of `.github/workflows/spatial-model.yaml`: `on.pull_request.branches: ["main", "eng/integration"]` and `on.push.branches: ["main"]` with `paths` (`docs/**`, `tools/beacon-lab/docs/**`, `scripts/docs/**`, `scripts/**/README.md`, `spatial/README.md`, the workflow file), `permissions: contents: read`, `concurrency` as in the precedent, one job with `actions/checkout@v4`, `actions/setup-node@v4` with `node-version-file: 'admin-ui/.nvmrc'`, steps `node --test scripts/docs/` and `node scripts/docs/check-doc-references.mjs`. No `npm ci`, no cache, no secrets.
- [x] 4.2 Validate the YAML locally: `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/docs-check.yaml'))"`; if `actionlint` is installed run it.

## 5. Final verification

- [x] 5.1 `node --test scripts/docs/` passes; `node scripts/docs/check-doc-references.mjs; echo $?` prints nothing and `0`.
- [x] 5.2 Mutation check: rename one referenced file in a scratch copy (or temporarily edit a token), confirm exit code 1 and the printed line, restore it (`git diff --stat` shows no stray change).
- [x] 5.3 `git diff --stat` touches only the files named in 2.x, `scripts/docs/*` and the workflow; no product code. Note: only files of 2.x plus the `scripts/field/README.md` path fix and the line-citation fixes in `MEASUREMENT_PROTOCOL.md`; no product code.
- [x] 5.4 `npx -y @fission-ai/openspec@1.3.1 validate fix-engineering-doc-drift --strict` passes.
- [ ] 5.5 Update `docs/engineering/backlog.yaml` (status) and tick completed boxes in this file; open the PR against `eng/integration` with a list of fixed documents and the allow/exclude entries with reasons under "Deviations".
