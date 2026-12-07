## 0. Preconditions

- [x] 0.1 EP-100 is on the base: `test -f admin-ui/scripts/bundle-gate.mjs && grep -n "chunkJS" admin-ui/scripts/bundle-gate.mjs` and `grep -n onlyExplicitManualChunks admin-ui/vite.config.ts`. If not, stop and set `status: blocked`.
- [x] 0.2 Record the baseline: `cd admin-ui && npm ci && npm run build && npm run check:bundle`. Quote in the PR: `chunkJS` (expected `assets/contracts-<hash>.js` 149342 raw / 51339 gzip), `initialJS` 244454, `totalJS` 737239, `css` 99694, `routeJS` of `src/EditorRoute.tsx` (424436) and `src/LegacyEditorRoute.tsx` (414152). Numbers that differ from these (base moved, for example EP-54 merged) replace the expected values in the spec checks of tasks 3.x; the limit 120000 stays.
- [x] 0.3 Check what EP-54 and others changed: `git diff origin/eng/integration --stat -- admin-ui/vite.config.ts admin-ui/scripts admin-ui/src/editor` and open PRs touching `admin-ui/vite.config.ts` or `bundle-budget.json` (`gh api repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open`). If EP-54 is merged, list its new modules under `src/editor/` for task 1.2.
- [x] 0.4 Create branch `eng/split-editor-shared-contracts-chunk` from `eng/integration`.

## 1. Measure and decide the groups (no code yet)

- [x] 1.1 Source composition of the chunk: `cd admin-ui && npx vite build --sourcemap --outDir /tmp/dist-sm` (outside git) and list `sources` with `sourcesContent` lengths of `assets/contracts-*.js.map` (script in the PR description, not committed). Quote the top 15 modules; expected: `LayoutEditor.tsx` 67764, `reachability.ts` 31293, `FloorplanImportPanel.tsx` 22342.
- [x] 1.2 Import graph of `src/editor/**`: for each module list its static value imports (technique of `src/editor/planReviewLazy.test.ts`). Fix the final `EDITOR_GROUPS` so that the order of design D1 holds and no group exceeds an estimated 70 KB output (source size times 0.51). Quote the table (module, group, source bytes, estimate) in the PR.

## 2. Tests first, then the rule

- [x] 2.1 Write `admin-ui/src/chunkGroups.test.ts` with the three scenarios of requirement "Editor code is split into dependency-ordered chunk groups": mapping (posix id, Windows-style id with backslashes, id with `?v=1`), unmapped ids (`LayoutEditor`, an unlisted editor module, a non-editor page, `node_modules`), and the dependency-order scan with a failure message that names importer and imported module. It fails first because the module does not exist.
- [x] 2.2 Extend `admin-ui/src/bundleGate.test.ts`: committed `bundle-budget.json` has `chunkJS.raw <= 120000` and `chunkJS.gzip <= 45000`; `verdicts()` on a synthetic measure with the largest lazy chunk 120001 raw fails with the exact message of the spec, 120000 passes. Fails first because the file has no `chunkJS`.
- [x] 2.3 (deviation: geometry, model, validation stay unlisted as EDITOR_FOUNDATION, see PR) Create `admin-ui/scripts/chunk-groups.mjs` (`EDITOR_GROUPS`, `editorChunk(id)`, design D2) and `chunk-groups.d.mts`; call `editorChunk` from `manualChunks` in `admin-ui/vite.config.ts` before the `react-vendor` rule, keeping `onlyExplicitManualChunks: true` and the `react-vendor` rule unchanged. Do not edit any file under `admin-ui/src/editor/`.
- [x] 2.4 `cd admin-ui && npm run build 2>&1 | tee /tmp/build.log; grep -ci circular /tmp/build.log` must print 0. If a circular chunk warning appears, move the shared module down a group (design D1) and repeat; do not suppress the warning.
- [x] 2.5 `grep -rn "contracts-" admin-ui/scripts admin-ui/tests admin-ui/playwright*.ts .github/workflows` finds no file-name dependency on the old chunk name; fix such a reference in the same commit if there is one.

## 3. Gate

- [x] 3.1 `cd admin-ui && npm run check:bundle`; read the `chunkJS` row and the sorted chunk table. Every lazy chunk at most 120000 raw. If one is above, re-cut the groups (task 1.2), do not raise the limit.
- [x] 3.2 Add `"chunkJS": { "raw": 120000, "gzip": <value> }` to `admin-ui/scripts/bundle-budget.json`, with `gzip` equal to the largest measured lazy chunk gzip rounded up to the next 5000 plus one further step of 5000 as headroom (the largest chunk is the unrelated ProductsPage; 17139 gives 25000) and at most 45000 (design D5). Quote the measured value and the limit in the PR.
- [x] 3.3 Prove the gate bites: temporarily set `"raw": 1000` in a scratch copy of the budget (not committed, for example `cp` to /tmp and run the script against the same dist with a patched path) or run the unit test of 2.2; quote that `check:bundle` prints `chunkJS.raw: ... exceeds budget ...` and exits 1.
- [x] 3.4 Compare before and after (task 0.2): `initialJS`, `totalJS`, `css`, `routeJS` of both editor routes within the limits of requirement "Chunk groups do not change what a route loads". Quote the chunk table. State what EP-112 would save for the legacy route, as a prediction from the `editor-import` size, not as a measurement.

## 4. Behaviour unchanged

- [x] 4.1 `cd admin-ui && npm run typecheck && npm test` (includes `planReviewLazy.test.ts` and the new tests).
- [x] 4.2 `cd admin-ui && npm run test:browser` on the packaged candidate (needs Playwright browsers: `npx playwright install --with-deps chromium` as in `ci.yaml`; if they cannot be installed in the session, read the CI job result of the PR and quote it). Editor specs, `lazy-routes.spec.ts` and `editor-plan-review.spec.ts` must pass without edits.
- [x] 4.3 (49 of 51 visual tests fail identically on integration in the cloud chromium, pre-existing; no baseline touched) `cd admin-ui && npm run test:visual` (or the CI job): baselines unchanged; any difference is a defect of this change and is not regenerated.

## 5. Verification

- [x] 5.1 `npx -y @fission-ai/openspec@1.3.1 validate split-editor-shared-contracts-chunk --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [x] 5.2 `git diff origin/eng/integration --stat` shows only `admin-ui/vite.config.ts`, `admin-ui/scripts/chunk-groups.mjs`, `admin-ui/scripts/chunk-groups.d.mts`, `admin-ui/scripts/bundle-budget.json`, the two test files and the change folder; no file under `admin-ui/src/editor/`.
- [x] 5.3 PR body: baseline and result table, group table, the circular-warning count, the two open questions about 120000 and `routeJS`, and the note "EP-54 overlap: merge order free, second PR re-runs `check:bundle`".
