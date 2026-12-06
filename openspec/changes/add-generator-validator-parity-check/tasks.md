## 0. Preconditions

- [ ] 0.1 Confirm EP-58 is merged: `ls tools/sim-lab/indooro_sim/storegen/validate.py tools/sim-lab/storegen/fixtures/*.layout.json tools/sim-lab/tests/storegen/test_drift.py` (all present). If missing, stop and report BLOCKER.
- [ ] 0.2 Re-verify the facts of design.md: `grep -c "throw badRequest" backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` (42), `grep -n "layoutDocumentValidator\.validate" backend/indooro_server/src/main/java/at/htl/service/LayoutService.java backend/indooro_server/src/main/java/at/htl/admin/service/StoreLayoutAdminService.java` (publish sequence), `grep -n "sim-lab\|tools/sim-lab" .github/workflows/sim-lab.yaml .github/workflows/ci.yaml`. If the validator changed, adapt design D3 and the case list, not the validator.
- [ ] 0.3 Baseline: `cd tools/sim-lab && python3 -m pytest tests/storegen -q` green; `git log -1 --format=%H`. Create branch `eng/add-generator-validator-parity-check` from `eng/integration`; `npx -y @fission-ai/openspec@1.3.1 validate add-generator-validator-parity-check --strict`.

## 1. Fixture file, schema, Python runner (tests first)

- [ ] 1.1 Write `tools/sim-lab/storegen/parity/layout-document-parity.schema.json` (design D2/D3 shapes: `schema`, `minCases`, `javaRejectSites`, `rules`, `divergences`, `cases`; unknown keys are errors; case id pattern `^[a-z0-9-]+$`) and write `tools/sim-lab/tests/storegen/test_layout_parity.py` with: schema check (stdlib validator of `indooro_sim.scenario`), `expand` helper, one parametrised test per case with the D7 failure text, case-count and divergence rules of D4 (missing, stale, uncited), the inventory check of D3 (extractor over `LayoutDocumentValidator.java`, site count, fragment coverage, every non-`constant` rule has a case), the summary line, and a test that `STOREGEN.md` lists exactly the divergence ids of the file. Start with an empty-ish file (`cases: []`, `minCases` 1) to see the failure texts.
- [ ] 1.2 Write the inventory: run the extractor once, list the 42 sites, group identical literals into rules (about 30), give each `id`, `javaMethod`, `fragment`, `mirror`. Set `javaRejectSites` 42.
- [ ] 1.3 Write about 60 cases, reading the Java source line by line (boundary pairs for each limit and regex): `gridSize` missing, 0, 1000, 1001, non-number; `elements` not a list, 5000 and 5001 (`expand`); element not an object; `type` missing, blank, 200 and 201 characters; id absent (publish rejects), `1`, `0`, `-1`, `9007199254740991`, `9007199254740992`, `1.0`, `"s"`, duplicate, `true`; `label`/`category` 200 and 201 characters, non-text; `meter` null, 0, -1, 1.5, `2147483647`, `2147483648`; shelf category `1/2`, `0/2`, `1/0`, `12345/2`, `1/1000`, `" 1/2 "` (spaces: both accept), `" 1/2"`, `"1/2٣"`, duplicate category on two shelves; `meter` not equal to section; `layoutCode` matching, not starting with category, bad shape; empty category with `layoutCode`, with non-empty `productPositions`, with neither (accept); non-shelf with category (accept); anchors: not covered by the copy (D-02 cases: bad pattern, duplicate, missing); beacons (D-01 cases: duplicate `beaconId`, uuid conflict, `major` without `minor`, `identityKey` forms); geometry (D-03 cases: `x` negative, outside grid, missing `width`, `width` 0). Every case: `expect` for both sides as the sources say (Java from the code, Python from running `validate_backend_rules`); where they differ before the fixes of group 3, record the expected post-fix verdict and leave the test red until group 3.
- [ ] 1.4 Register D-01 to D-04 (design D4) with reason, impact, closeBy; cite them from the cases of 1.3.
- [ ] 1.5 Verification: `cd tools/sim-lab && python3 -m pytest tests/storegen/test_layout_parity.py -q` fails only for the five differences of group 3 (note the failing case ids in the PR).

## 2. Java runner (tests first)

- [ ] 2.1 Write `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java` (plain JUnit 5, `new LayoutDocumentValidator()`, Jackson `ObjectMapper`): load the file from `System.getProperty("layout.parity.dir", "../../tools/sim-lab/storegen/parity")`; same `expand`; run `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors` in order; record verdict and the rejecting step; for `reject` assert the message contains the fragment of the case's rule; apply the divergence rules of D4; assert `cases >= minCases`; print the summary line; also run the five `../../tools/sim-lab/storegen/fixtures/*.layout.json` files expecting accept (list the directory, assert 5 files so a vanished fixture fails).
- [ ] 2.2 Verification: `cd backend/indooro_server && mvn -B test -Dtest=LayoutDocumentParityTest` passes (no Docker, no Quarkus; do not run full `mvn verify`). If it fails on a case, the file is wrong (the backend is the reference): fix the case.
- [ ] 2.3 Sanity check, not committed: in a scratch copy change one limit (for example `MAX_TEXT_LENGTH` 200 to 201) and confirm the Java test fails with a case id; restore.

## 3. Close the cheap differences in the copy (red first, from group 1)

- [ ] 3.1 `tools/sim-lab/indooro_sim/storegen/validate.py` lines 72-130 only: `CATEGORY_RE` and the layout-code regex use `[0-9]` instead of `\d`; replace `cat.strip()` by a helper `_java_trim` (strip characters `<= " "` only); a shelf with empty category and a non-empty `layoutCode` or non-empty list `productPositions` is a rule finding (message ends `(validatePublishedShelfRouting)`); `meter` must be an int in `0..2147483647`; element `type` must be a non-blank string of at most 200 characters (`validate`). Each change keeps the message style of its neighbours.
- [ ] 3.2 Run `cd tools/sim-lab && python3 -m pytest tests/storegen -q`: the parity test is green and `test_fixtures.py`, `test_build.py`, `test_archetypes_batch.py`, `test_validate.py` pass unchanged (generator output byte-identical). If a generated fixture changes, stop and report; do not regenerate.
- [ ] 3.3 Add one regression test per fixed difference to `tests/storegen/test_validate.py` (the five rejecting inputs from proposal.md), named after the Java method.

## 4. CI wiring

- [ ] 4.1 `.github/workflows/sim-lab.yaml`: add `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` and `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java` to both `paths` lists (push and pull_request). Nothing else in the file.
- [ ] 4.2 `.github/workflows/ci.yaml`: add `- 'tools/sim-lab/storegen/**'` to `filters.backend` of the `changes` job. Nothing else in the file.
- [ ] 4.3 Check by reading the two diffs (`git diff -U0 .github`): exactly 2 + 1 lines added. Cannot be executed locally: mark in the PR that the first PR run is the proof; the scenarios "Validator-only change runs the Python side" and "Fixture-only change runs the Java side" are verified by that PR's check list (list the checks in the PR).

## 5. Documentation

- [ ] 5.1 `tools/sim-lab/docs/STOREGEN.md` section on backend rules (lines about 53-58): replace "a copy, drift is not detected automatically" with the parity mechanism, the divergence table (D-01 to D-04, same ids as the file), and "How to add a rule or a case" (backend rule changed: edit the fixture, run both commands). Update the docstring of `validate_backend_rules` (validate.py:73-74) the same way.
- [ ] 5.2 `tools/sim-lab/storegen/parity/README.md`: file format, how both runners report, the commands, the no-skip rule, what the check does not prove (example-based).

## 6. Verification

- [ ] 6.1 `cd tools/sim-lab && python3 -m pytest tests -q` (whole sim-lab suite).
- [ ] 6.2 `cd backend/indooro_server && mvn -B test -Dtest='LayoutDocumentParityTest,LayoutDocumentValidatorTest,LayoutDocumentValidatorPropertyTest'`.
- [ ] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 6.4 Record in the PR: the five found differences (before/after), the case count, the divergence list, "Found, not fixed" for anything the cases revealed in the backend itself (do not change the backend).
- [ ] 6.5 Do not tick: nothing here is tagged local, device or human.
