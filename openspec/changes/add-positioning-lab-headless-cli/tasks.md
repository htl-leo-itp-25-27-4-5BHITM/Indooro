## 0. Preconditions

- [ ] 0.1 Record the starting state: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm run typecheck && npm test` pass; note the test counts in the PR description (do not write them into docs).
- [ ] 0.2 Check whether `extend-positioning-lab-for-benchmarks` (EP-11) is merged: `git log --oneline -- tools/beacon-lab/src/core/types.ts`. If merged, read the new `DataOrigin` union and use it in task 2.3; if not, use `real | synthetic`. Do not wait for EP-11.
- [ ] 0.3 Confirm no other change is writing `tools/beacon-lab/**` (lane `beaconlab`): `gh pr list --state open --search "tools/beacon-lab"`; if one is open, rebase on it before editing `package.json`, `README.md` and `.github/workflows/beacon-lab.yaml`.
- [ ] 0.4 Confirm the real names used by the design still exist: `grep -n "export function runPositioning\|export async function runImport\|export function floorPlanFromIndooroLayout\|export function buildResultsJson\|export function buildLimitations\|export const TOOL_VERSION" -r tools/beacon-lab/src`.
- [ ] 0.5 Create branch `eng/add-positioning-lab-headless-cli` from `eng/integration`; commit small, push often.

## 1. Tests first (fail until sections 2 and 3)

- [ ] 1.1 `tools/beacon-lab/src/cli/args.test.ts`: parsing of every flag, defaults, `--confirm-scale ""` rejected, half path-loss model rejected, unknown flag rejected, numbers validated (NaN, negative where invalid), `--help` text lists every flag.
- [ ] 1.2 `tools/beacon-lab/src/cli/gates.test.ts`: the four scenarios of the gates requirement (pass, fail, null value, several failures) against hand-built `ErrorMetrics`, including unit `m` and `LE`.
- [ ] 1.3 `tools/beacon-lab/src/cli/headless.test.ts`: deterministic ids and timestamps with a fixed `now`; equal to a direct `runPositioning` call (metrics, dynamic, configHash); origin resolution order flag, file, filename, default; scale stays unconfirmed without a note; layout error and `ok: false` import raise `CliDataError`; unknown beacon ids stay a warning; `knn-fingerprint` without calibration raises `CliDataError`; overlapping calibration raises `LeakageError`.
- [ ] 1.4 `tools/beacon-lab/src/cli/main.test.ts`: `runCli` with injected `CliIo` and in-memory files: exit codes 0 to 4, stdout empty on error, stdout only the JSON on success, `--out` writes the file and leaves stdout empty, `--format csv` equals `resultsToCsv([result])`, `--include-estimates` adds `estimates`, `cli.engine` and `limitations` present, config override tests of the spec, two runs with the same `--now` byte-identical.
- [ ] 1.5 `tools/beacon-lab/src/cli/golden.test.ts`: runs `runCli` on `samples/synthetic-indooro-recording.jsonl` and `samples/layout-synthetic-testraum.json`, compares with `samples/cli/expected-weighted-centroid.json` (numbers within relative 1e-9, rest exact); the test never writes.
- [ ] 1.6 `tools/beacon-lab/src/cli/closure.test.ts`: import-closure check of decision 6 over `src/cli/*.ts` (fails when React, any `ui/` module except `ui/components/metricDefinitions` (imported by `report/reportModel.ts`), `../map/`, `ReportPreview` or `data/store` is reachable).
- [ ] 1.7 `tools/beacon-lab/src/cli/smoke.test.ts`: one `child_process.spawnSync("npx", ["tsx", "src/cli/main.ts", "evaluate", ...])` call with a 60 s timeout on the sample, asserting exit code 0 and `cli.engine` in the parsed stdout; skipped when `process.env.BEACON_LAB_SKIP_SPAWN === "1"`.

## 2. Implementation

- [ ] 2.1 `src/cli/args.ts`: hand-written parser (no new dependency) producing `CliOptions`; usage text in German consistent with the Lab; flags `--recording`, `--layout`, `--demo-plan`, `--calibration` (repeatable), `--algorithm`, `--config`, `--matching`, `--tolerance-sec`, `--kind`, `--origin`, `--rssi-at-1m`, `--exponent`, `--meters-per-unit`, `--confirm-scale`, `--out`, `--format`, `--include-estimates`, `--now`, `--git-commit`, the five gate flags, `--help`.
- [ ] 2.2 `src/cli/gates.ts`: `evaluateGates(metrics, specs)` per design decision 4; pure.
- [ ] 2.3 `src/cli/headless.ts`: `evaluateHeadless` per design decision 2, `DATA_ORIGINS`, `CliDataError`; imports limited by decision 6. Import `report/reportModel` and `report/exports` directly, not `report/index`.
- [ ] 2.4 `src/cli/output.ts`: `buildCliOutput` per design decision 3 (parse `buildResultsJson`, add `limitations` and `cli`, serialise); base names only in `inputs`.
- [ ] 2.5 `src/cli/main.ts`: `runCli(argv, io)` with the exit-code table, stderr diagnostics; bottom of the file calls `runCli(process.argv.slice(2), nodeIo).then(process.exit)` only when executed directly (`import.meta.url` check) so tests can import it.
- [ ] 2.6 Run `cd tools/beacon-lab && npx vitest run src/cli` until green, then `npm run typecheck`.

## 3. Scripts, golden file, docs, CI

- [ ] 3.1 `package.json`: add `"cli": "tsx src/cli/main.ts"` and `"cli:golden": "tsx src/cli/main.ts evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --algorithm weighted-centroid --now 2026-01-01T00:00:00.000Z --out samples/cli/expected-weighted-centroid.json"`. Do not touch the `generate:samples` line (owned by EP-11).
- [ ] 3.2 Run `npm run cli:golden`, review the file by hand (origin `synthetic`, unit `LE`, warnings present, no absolute paths), commit it.
- [ ] 3.3 `tools/beacon-lab/docs/CLI.md` (German, like the other lab docs): purpose, boundary to the Swift benchmark (AD-6), every flag, exit codes, output fields, one CI example, how to refresh the golden file, what the numbers do and do not mean. Add one row to the command table in `README.md` and one line in `docs/TESTING.md` (no counts).
- [ ] 3.4 `.github/workflows/beacon-lab.yaml`, job `test`, after `npm test`: step `Run CLI on the synthetic sample` executing `npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --max-failure-rate 1 --min-epochs 1 --now 2026-01-01T00:00:00.000Z --out "$RUNNER_TEMP/cli-result.json"` and `jq -e '.cli.engine == "lab-approximation" and .hasSyntheticData == true' "$RUNNER_TEMP/cli-result.json"`.
- [ ] 3.5 Add a boundary sentence to `tools/beacon-lab/docs/ALGORITHMS.md`: the CLI evaluates Lab approximations; decisions use the benchmark of EP-09.

## 4. Final verification

- [ ] 4.1 `cd tools/beacon-lab && npm run typecheck && npm test && npm run build` pass.
- [ ] 4.2 `cd tools/beacon-lab && npm run cli -- evaluate --demo-plan --recording samples/synthetic-example.json --now 2026-01-01T00:00:00.000Z | jq '.cli.engine, .results[0].metrics.unit'` prints `"lab-approximation"` and `"LE"`; an invalid flag exits 1; `echo $?` after a failing gate (`--max-median 0.0001`) prints 4.
- [ ] 4.3 `git status` shows no change in `tools/beacon-lab/src/{positioning,data,report,core,ui,map}`.
- [ ] 4.4 `npx -y @fission-ai/openspec@1.3.1 validate add-positioning-lab-headless-cli --strict` passes.
- [ ] 4.5 Open the PR against `eng/integration`; tick tasks only for what was run. (Mensch: first real campaign evaluation with the CLI is not part of this change.)
