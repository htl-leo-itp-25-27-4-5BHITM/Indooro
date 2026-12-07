## Why

`docs/engineering/routine/SCENARIO-MATRIX.md` (integration `5313b423`; recount at implementation in design.md: 17 after the merge-up, 11 rows dropped) has 18 rows marked `fehlt`. The course check of 2026-12-06 22:40 counted 11 at the time. Twelve of the 18 name a `#### Scenario:` whose THEN no test can assert, because the scenario describes a review step, a future change, a documentation sentence or a one-time `git diff`:

- `EP-04 Single-beacon proximity fallback is shown` (matrix line 220): the GIVEN is "a proximity fallback is implemented"; none is (the only `proximity` in Swift app code is the recorded `BeaconProximityClass`, `BeaconManager.swift:979`).
- `EP-22 Future import implementation starts` and `Current runtime is described` (lines 619, 620).
- `EP-40 Turn-by-turn is requested` (895), `Estimator and session code untouched` (929), `Existing tests unchanged` (930).
- `A new backend route is needed by the app` and `Backend changes a consumed route` for EP-74, EP-79, EP-80 (lines 1938, 1939, 1787, 1788, 1948, 1949).

A scenario no test can assert is not a requirement check, it is a standing red row. The only ways to turn it green are a fake test or silence. This change removes the scenario form and keeps the rule as requirement text, so that the matrix can reach `fehlt` for assertable rows only, and every remaining `fehlt` is a real missing test.

The other six `fehlt` rows are assertable and stay (classification in `design.md`).

## What Changes

- Spec only. Four MODIFIED requirements in three capabilities remove the unassertable scenarios and keep their rule as non-scenario text (SHALL sentences marked as proposal, documentation or review rules). One scenario (`Store list request is built`) is added where removal would leave a requirement without a scenario; an existing test already asserts it.
- The same edit is applied in place to the unarchived deltas of EP-04, EP-22, EP-40, EP-74, EP-79 and EP-80, so that archiving them in any order cannot reinstate the scenarios (exception: `fix-ios-contract-and-spec-drift`, see Impact).
- `scripts/docs/check-scenario-matrix.mjs` plus unit test and one step in `docs-check.yaml`: the matrix may not list the dropped rows, the `fehlt` count per summary row matches the body, and every `fehlt` row must be in a committed allowed list (a ratchet that only goes down).
- `SCENARIO-MATRIX.md`: the 12 rows are removed, summary counts adjusted, a note names this change.

## Capabilities

### Modified Capabilities

- `mobile-positioning-navigation`: requirements `Blue Dot requires enough fresh beacon data` and `Route guidance is a map line, not turn-by-turn MVP`.
- `pdf-catalog-import`: requirement `PDF import is a planned catalog ingestion capability`.
- `ios-backend-integration`: requirement `iOS app consumes a fixed set of anonymous routes`.

`navigation-guidance` (ADDED by the unarchived EP-40 change, not in `openspec/specs/`) is edited in place in that change; no delta of this change names it.

## Impact

- Files: `openspec/changes/{fix-positioning-pipeline-defects,add-belegplan-pdf-catalog-import,add-guidance-instructions-model,add-ios-offline-store-package-client,add-shopper-list-refresh-by-ids,add-ios-offer-stop-in-route}/specs/**` (scenario removal only), `scripts/docs/check-scenario-matrix.{mjs,test.mjs}`, `scripts/docs/scenario-matrix-check.json`, `.github/workflows/docs-check.yaml` (one step), `docs/engineering/routine/SCENARIO-MATRIX.md`.
- Cloud class 1, lane `docs`, about 250 changed lines (implementation estimate). No product code, no API, no migration, no dependency.
- Archive order (human step): this change first, then the six edited ones. Its MODIFIED text is a copy of today's main specs, so archived after the others it would drop their additions (routes of `ios-backend-integration`, the aging sentence of EP-04). Recorded in `design.md` and in the task 0.2 hand-over note.
- `fix-ios-contract-and-spec-drift` (other people's change, `CLOUD-ROUTINE.md` section 2b: never edit) also carries the two route scenarios. It is not edited. Whoever archives it must apply the same removal; open question 3.
- Not in this change: the six assertable `fehlt` rows (tests, other lanes), building a proximity fallback (team decision), a doc-content checker for the PDF import sentence.
