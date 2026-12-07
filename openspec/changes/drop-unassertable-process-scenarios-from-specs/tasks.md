## 0. Preconditions

- [ ] 0.1 Branch `eng/drop-unassertable-process-scenarios-from-specs` from `eng/integration`; PR against `eng/integration`. Merge `eng/integration` first. Lane `docs`: no other `docs` change in progress (`docs/engineering/backlog.yaml`).
- [ ] 0.2 Merge `eng/integration`, then recount: `grep -c '\*\*fehlt\*\*' docs/engineering/routine/SCENARIO-MATRIX.md` (18 at planning time, `5313b423`). Rows that turned green since: drop them from the lists below. New `fehlt` rows added by others: they are not dropped here; they must be listed in `allowedFehlt` (task 1.1) only after review confirms they are assertable (class b), and are named in design.md.
- [ ] 0.3 Hand-over note in the PR description: archive this change before `fix-positioning-pipeline-defects`, `add-belegplan-pdf-catalog-import`, `add-guidance-instructions-model`, `add-ios-offline-store-package-client`, `add-shopper-list-refresh-by-ids`, `add-ios-offer-stop-in-route` (design.md, Risks). Never run `openspec archive`.

## 1. Tests first: matrix check

- [ ] 1.1 Create `scripts/docs/scenario-matrix-check.json` with `dropped` = the 12 rows of design.md (`{"change": "EP-04", "scenario": "Single-beacon proximity fallback is shown"}`, `EP-22` x2, `EP-40` x3, `EP-74` x2, `EP-79` x2, `EP-80` x2) and `allowedFehlt` = the class b rows still `fehlt` after the merge-up of task 0.2 (6 at planning time, by `{change, scenario}`). After the merge-up, recount: every `fehlt` row not in `dropped` must be in `allowedFehlt`, or be classified in design.md first.
- [ ] 1.2 Create `scripts/docs/check-scenario-matrix.test.mjs` (`node:test`, temp-dir fixtures like `check-technology-study.test.mjs`): fails on a dropped row present; fails when a `fehlt` row not in `allowedFehlt` exists; fails when the Summary `fehlt` column differs from the body count; passes on a clean fixture; exit codes 0, 1, 2 (usage).
- [ ] 1.3 Create `scripts/docs/check-scenario-matrix.mjs` (Node built-ins only; usage `node scripts/docs/check-scenario-matrix.mjs [--matrix <file>] [--config <file>]`; defaults are the two real files).
- [ ] 1.4 Run `node scripts/docs/check-scenario-matrix.mjs`; it MUST fail on the unchanged matrix (the 12 dropped rows are present). Quote the output in the PR. This is the red state.
- [ ] 1.5 `node --test "scripts/docs/*.test.mjs"` passes.

## 2. Spec edits in the unarchived changes

Each edit deletes the named `#### Scenario:` blocks and adds the sentence given in this change's delta to the requirement text; nothing else changes. Check with `git diff` that only those lines move.

- [ ] 2.1 `openspec/changes/fix-positioning-pipeline-defects/specs/mobile-positioning-navigation/spec.md`: drop `Single-beacon proximity fallback is shown` (line 16), add the sentence about an approximate state to `Blue Dot requires enough fresh beacon data`, keeping the aging text of that delta.
- [ ] 2.2 `openspec/changes/add-belegplan-pdf-catalog-import/specs/pdf-catalog-import/spec.md`: drop `Future import implementation starts` (16) and `Current runtime is described` (21), add the two rule sentences; keep the Belegplan wording of the requirement.
- [ ] 2.3 `openspec/changes/add-guidance-instructions-model/specs/mobile-positioning-navigation/spec.md`: drop `Turn-by-turn is requested` (11), add the proposal-rule sentence.
- [ ] 2.4 `openspec/changes/add-guidance-instructions-model/specs/navigation-guidance/spec.md`: delete the requirement `Guidance does not change positions, routes or thresholds` (line 181 to before `The app shows the instruction...`) and add its two sentences to `Instructions are generated from route geometry only` (design decision 3).
- [ ] 2.5 `openspec/changes/{add-ios-offline-store-package-client,add-shopper-list-refresh-by-ids,add-ios-offer-stop-in-route}/specs/ios-backend-integration/spec.md`: drop both route scenarios (lines 6 and 11), add the two proposal-rule sentences to `iOS app consumes a fixed set of anonymous routes`. Do not touch `fix-ios-contract-and-spec-drift` (other author, `CLOUD-ROUTINE.md` 2b).
- [ ] 2.6 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes (each of the six changes still has at least one scenario per requirement).

## 3. Matrix update

- [ ] 3.1 In `docs/engineering/routine/SCENARIO-MATRIX.md` delete the 12 rows of design.md rows 1-12; in the Summary table lower `Scenarios` and `fehlt` for EP-04 (-1, -1), EP-22 (-2, -2), EP-40 (-3, -3), EP-74 (-2, -2), EP-79 (-2, -2), EP-80 (-2, -2). Add under the Summary one line: "Scenarios removed from the specs by `drop-unassertable-process-scenarios-from-specs` (EP-127): 12 rows, listed in `scripts/docs/scenario-matrix-check.json`."
- [ ] 3.2 Add the row `EP-127` for the added scenario of this change: requirement `iOS app consumes a fixed set of anonymous routes`, scenario `Store list request is built`, test `IndooroNetworkingTests/EndpointRequestTests::testListStores`. Count it in the Summary row of EP-127 (1 scenario, covered). Add the Summary row `EP-127 drop-unassertable-process-scenarios-from-specs | 1 | 1 | 0 | 0 | 0` (scenarios 1, covered 1, tagged 0, fehlt 0, partial 0) so that the Summary equals the body.
- [ ] 3.3 `node scripts/docs/check-scenario-matrix.mjs` passes (green). `grep -c '\*\*fehlt\*\*'` prints 6; the six rows are EP-68 x2 (EP-125), EP-49, EP-80 `The item becomes a stop`, EP-104, EP-110.

## 4. CI wiring

- [ ] 4.1 `.github/workflows/docs-check.yaml`: add step "Scenario matrix" running `node scripts/docs/check-scenario-matrix.mjs` after "Document references"; the matrix is already under `docs/**`, so the path filter needs no change.
- [ ] 4.2 `node scripts/docs/check-doc-references.mjs` passes (the new script and json are named only where they exist).

## 5. Verification

- [ ] 5.1 `node --test "scripts/docs/*.test.mjs"`, `node scripts/docs/check-scenario-matrix.mjs`, `node scripts/docs/check-doc-references.mjs`: quote results in the PR.
- [ ] 5.2 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [ ] 5.3 `git diff --stat origin/eng/integration` shows only `openspec/changes/**/specs/**`, `scripts/docs/**`, `.github/workflows/docs-check.yaml`, `docs/engineering/routine/SCENARIO-MATRIX.md` and the change's own files.
- [ ] 5.4 Independent review by an agent that did not write the change: for each of the 12 rows, is the scenario really gone from main-spec delta and in-place delta, is the rule still in text, does every requirement keep a scenario.
