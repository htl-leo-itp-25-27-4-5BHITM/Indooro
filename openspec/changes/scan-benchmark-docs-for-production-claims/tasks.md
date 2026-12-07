## 0. Preconditions

- [x] 0.1 Confirm EP-70 is merged: `ls backend/indooro_server/src/test/resources/perf/README.md backend/indooro_server/src/test/java/at/htl/perf/PerfReportTest.java`.
- [x] 0.2 Confirm no open change edits the same files: `grep -rln "check-benchmark-claims\|benchmark-claims-check" openspec/changes docs/engineering/backlog.yaml` (only this change) and note open changes that edit `.github/workflows/docs-check.yaml` (`grep -rl "docs-check.yaml" openspec/changes`); add lines only, merge conflicts are resolved by keeping both.
- [x] 0.3 Read `.github/test-inventory.json` entry with prefix `scripts/docs/` (command `node --test "scripts/docs/*.test.mjs"`): the new test file is covered by the glob, no inventory edit expected.
- [x] 0.4 Probe: run the unit pattern of design decision 2 over the two included documents and record in the PR that there are 0 matches (otherwise decide per match: label it in the document, or allow-list with a reason).

## 1. Tests first

- [x] 1.1 Create fixtures `scripts/docs/fixtures/benchmark-claims/unlabelled.md` ("Search answers in 40 ms.") and `labelled.md` ("On synthetic input the simulated run takes 40 ms."), plus `counts.md` (cells, inline code, fenced block with `5 ms`) and `other-paragraph.md` (label in the first paragraph, "40 ms" in the second).
- [x] 1.2 Create `scripts/docs/check-benchmark-claims.test.mjs` (`node:test`, pattern of `check-scenario-matrix.test.mjs`, temp directory per test): scenarios "Unlabelled latency claim" (exit 1, message), "Labelled quantity", "Counts and code are not claims", "Disclaimer paragraph deleted", "Allow entry that no longer matches", "Reason too short" (exit 2), glob without file (exit 2), units `req/s`, `msec`, `milliseconds`, `2.5s` and `concurrent users`, label in a different paragraph still fails, allow entry suppresses a finding and is not stale, and the probe of design decision 2: the committed perf README and corpus README yield 0 findings.
- [x] 1.3 Negative control on the real file: the test copies `backend/indooro_server/src/test/resources/perf/README.md` into a temp tree, appends "Throughput is 500 req/s.", runs the CLI with the committed configuration and `--root <temp>`, expects exit 1; the unmodified copy expects exit 0.
- [x] 1.4 Test that reads `.github/workflows/docs-check.yaml` text and asserts the step `Benchmark documents` and the path line `'backend/indooro_server/src/test/resources/perf/**'` occur under both `pull_request` and `push` (the `tools/**` line is already there and is asserted too).
- [x] 1.5 Run `node --test scripts/docs/check-benchmark-claims.test.mjs` before any implementation exists; it MUST fail (red state, quote the failure in the PR).

## 2. Implementation

- [x] 2.1 Create `scripts/docs/check-benchmark-claims.mjs` (Node built-ins only; export `checkDocument(text, config)`; CLI `node scripts/docs/check-benchmark-claims.mjs [--root <dir>] [--config <file>]`; reuse the glob-to-regex idea of `check-doc-references.mjs` by copying the small function, no cross-import of an unexported helper).
- [x] 2.2 Create `scripts/docs/benchmark-claims-check.json` as in design "Data shapes", empty `allow`.
- [x] 2.3 Edit `.github/workflows/docs-check.yaml`: add the path line `'backend/indooro_server/src/test/resources/perf/**'` to `pull_request` and to `push` (no `tools/sim-lab/benchmark/**` line: `tools/**` exists); add step `Benchmark documents` with `run: node scripts/docs/check-benchmark-claims.mjs` after `Scenario matrix`.
- [x] 2.4 Edit `docs/engineering/routine/SCENARIO-MATRIX.md` row EP-70 "No production claim in text": status covered by `scripts/docs/check-benchmark-claims.test.mjs::<test name>` and keep the `PerfReportTest` reference for the report; update the EP-70 summary row (Covered 26 to 27, partial 2 to 1; the other partial row `hitsTotal` rule stays) so `node scripts/docs/check-scenario-matrix.mjs` stays green.

## 3. Final verification

- [x] 3.1 `node --test "scripts/docs/*.test.mjs"` green.
- [x] 3.2 `node scripts/docs/check-benchmark-claims.mjs && node scripts/docs/check-scenario-matrix.mjs && node scripts/docs/check-doc-references.mjs` exit 0.
- [x] 3.3 Manual negative control, result in the PR: append "Latency is 12 ms." to the perf README, run the checker (exit 1), revert.
- [x] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate scan-benchmark-docs-for-production-claims --strict`.
- [x] 3.5 After merge: the first `Docs check` run on the pull request shows step `Benchmark documents` (read it with `gh run view`). Run 47743362109 on standing PR #284 (head 0acfcbb6), job References, step `Benchmark documents` success.
