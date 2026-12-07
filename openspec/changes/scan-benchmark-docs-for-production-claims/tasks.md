## 0. Preconditions

- [ ] 0.1 Confirm EP-70 is merged: `ls backend/indooro_server/src/test/resources/perf/README.md backend/indooro_server/src/test/java/at/htl/perf/PerfReportTest.java`.
- [ ] 0.2 Confirm no open change edits the same files: `grep -rln "check-benchmark-claims\|benchmark-claims-check" openspec/changes docs/engineering/backlog.yaml` (only this change) and note open changes that edit `.github/workflows/docs-check.yaml` (`grep -rl "docs-check.yaml" openspec/changes`); add lines only, merge conflicts are resolved by keeping both.
- [ ] 0.3 Read `.github/test-inventory.json` entry with prefix `scripts/docs/` (command `node --test "scripts/docs/*.test.mjs"`): the new test file is covered by the glob, no inventory edit expected.
- [ ] 0.4 Probe: run the unit pattern of design decision 2 over the two included documents and record in the PR that there are 0 matches (otherwise decide per match: label it in the document, or allow-list with a reason).

## 1. Tests first

- [ ] 1.1 Create fixtures `scripts/docs/fixtures/benchmark-claims/unlabelled.md` ("Search answers in 40 ms.") and `labelled.md` ("On synthetic input the simulated run takes 40 ms."), plus `counts.md` (cells, inline code, fenced block with `5 ms`).
- [ ] 1.2 Create `scripts/docs/check-benchmark-claims.test.mjs` (`node:test`, pattern of `check-scenario-matrix.test.mjs`, temp directory per test): scenarios "Unlabelled latency claim" (exit 1, message), "Labelled quantity", "Counts and code are not claims", "Disclaimer paragraph deleted", "Allow entry that no longer matches", "Reason too short" (exit 2), glob without file (exit 2), `req/s` and `concurrent users` units, label in a different paragraph still fails.
- [ ] 1.3 Negative control on the real file: the test copies `backend/indooro_server/src/test/resources/perf/README.md` into a temp tree, appends "Throughput is 500 req/s.", runs the CLI with the committed configuration and `--root <temp>`, expects exit 1; the unmodified copy expects exit 0.
- [ ] 1.4 Test that reads `.github/workflows/docs-check.yaml` text and asserts the step `Benchmark documents` and both path lines occur under `pull_request` and `push`.

## 2. Implementation

- [ ] 2.1 Create `scripts/docs/check-benchmark-claims.mjs` (Node built-ins only; export `checkDocument(text, config)`; CLI `node scripts/docs/check-benchmark-claims.mjs [--root <dir>] [--config <file>]`; reuse the glob-to-regex idea of `check-doc-references.mjs` by copying the small function, no cross-import of an unexported helper).
- [ ] 2.2 Create `scripts/docs/benchmark-claims-check.json` as in design "Data shapes", empty `allow`.
- [ ] 2.3 Edit `.github/workflows/docs-check.yaml`: add path lines `'backend/indooro_server/src/test/resources/perf/**'` and `'tools/sim-lab/benchmark/**'` to `pull_request` and `push`; add step `Benchmark documents` with `run: node scripts/docs/check-benchmark-claims.mjs` after `Scenario matrix`.
- [ ] 2.4 Edit `docs/engineering/routine/SCENARIO-MATRIX.md` row EP-70 "No production claim in text": status covered by `scripts/docs/check-benchmark-claims.test.mjs::<test name>` and keep the `PerfReportTest` reference for the report; update the summary counts so `node scripts/docs/check-scenario-matrix.mjs` stays green.

## 3. Final verification

- [ ] 3.1 `node --test "scripts/docs/*.test.mjs"` green.
- [ ] 3.2 `node scripts/docs/check-benchmark-claims.mjs && node scripts/docs/check-scenario-matrix.mjs && node scripts/docs/check-doc-references.mjs` exit 0.
- [ ] 3.3 Manual negative control, result in the PR: append "Latency is 12 ms." to the perf README, run the checker (exit 1), revert.
- [ ] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate scan-benchmark-docs-for-production-claims --strict`.
- [ ] 3.5 After merge: the first `Docs check` run on the pull request shows step `Benchmark documents` (read it with `gh run view`).
