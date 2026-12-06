## Why

`tools/sim-lab/indooro_sim/storegen/validate.py` (`validate_backend_rules`, lines 72-130) is a hand-written Python copy of the backend `LayoutDocumentValidator` (`backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java`, 342 lines, 42 `throw badRequest(...)` sites). Its docstring says it: "A copy, not a link: drift is not detected automatically" (also `tools/sim-lab/docs/STOREGEN.md:58`). Source: "Found, not fixed" of PR 384 (EP-58). If the backend tightens a rule, the generator keeps producing layouts the backend rejects on publish; if the copy is wrong, the generator rejects or accepts layouts for no reason. Nothing fails.

What exists today is thinner than it looks. `tools/sim-lab/tests/storegen/test_drift.py::test_backend_constants_match_java_source` pins five numeric constants by regex on the Java source (`MAX_DOCUMENT_BYTES`, `MAX_ELEMENTS`, `MAX_TEXT_LENGTH`, `MAX_GRID_DIMENSION`, `MAX_MOBILE_ELEMENT_ID`). Rules, regexes, field lists and method behaviour are not compared. `.github/workflows/sim-lab.yaml` triggers only on `tools/sim-lab/**` and a few shared paths, so a PR that edits only `LayoutDocumentValidator.java` does not even run that test.

Reproduced on 2026-12-06 with `validate_backend_rules` (Python side run, Java side read from the source; verdicts are of code, not measurements). The copy already differs from the original:

| Input (published profile) | Python copy | Java |
|---|---|---|
| shelf `category` `" 1/2"` (no-break space) | accepts (`str.strip` removes it) | rejects (`String.trim` keeps it, regex fails) |
| shelf `category` `"1/2٣"` (Arabic-Indic digit) | accepts (`\d` is Unicode in Python) | rejects (`\d` is ASCII in Java) |
| shelf with empty `category` and `layoutCode` `"1/2/3/4"` | accepts (`if not cat: continue`) | rejects ("braucht fuer Produktziele eine Regal-Kategorie", `validatePublishedShelfRouting`) |
| checkout with `meter` 2147483648 | accepts | rejects (`canConvertToInt`, `validateMeter`) |
| element without `type` | accepts | rejects (`validate`, `.type ist erforderlich`) |

Beacon rules (`validateBeacon`, lines 245-300), anchor rules (`validateAnchors`) and `beaconId`/`type` text limits are not mirrored at all. The generator emits only `shelf`, `checkout` and `entrance` (`ALLOWED_TYPES`, validate.py:24), so none of this hurts today; it is exactly the silent drift the source finding names.

## What Changes

- One shared fixture file `tools/sim-lab/storegen/parity/layout-document-parity.json` (schema `indooro-layout-parity/1`): small layouts (about 60 cases) with the expected verdict of the Java validator and of the Python copy, a rule inventory (every Java rejection message of `LayoutDocumentValidator`, with a message fragment and the cases that exercise it) and a divergence register (intentional differences, each with id, reason, generator impact and how it closes).
- Java runner `LayoutDocumentParityTest` (plain JUnit, no Quarkus) runs every case through the publish sequence (`validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`, as `LayoutService.java:203-205` and `StoreLayoutAdminService.java:117-119, 198-200` do) and also runs the five committed generator layouts `tools/sim-lab/storegen/fixtures/*.layout.json`.
- Python runner `tools/sim-lab/tests/storegen/test_layout_parity.py` runs the same cases through `validate_backend_rules` and checks the inventory against the Java source: every `throw badRequest(...)` site must map to an inventory entry, so a new or reworded Java rule fails the Python run until it is registered.
- A mismatch names the case id, the rule id, both verdicts and the two ways out (fix the copy, or register a divergence). A registered divergence that no longer diverges also fails (stale). No runner has a skip mechanism.
- The first run fails on the five differences in the table; this change closes the cheap ones in `validate.py` (ASCII digits, `trim` semantics, empty-category product targets, `meter` int range, `type` required: about 15 lines, generator output byte-identical) and registers the structural ones (beacons, anchors, geometry that lives in `check()` not in `validate_backend_rules`) as divergences D-01 to D-04.
- CI: two one-line path additions so each runner also runs when only the other side changes: `.github/workflows/sim-lab.yaml` (add the Java validator file and the Java parity test) and `.github/workflows/ci.yaml` backend filter (add `tools/sim-lab/storegen/**`).

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `synthetic-store-generation` (ADDED, capability from EP-58, not yet archived): the generator's copy of the backend document rules is pinned to the backend by shared cases and an inventory.
- `store-layout-management` (ADDED): a change to `LayoutDocumentValidator` rejection rules requires a matching parity inventory entry.

## Impact

- New: `tools/sim-lab/storegen/parity/layout-document-parity.json` (+ `README.md`), `tools/sim-lab/tests/storegen/test_layout_parity.py`, `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java`.
- Edited: `tools/sim-lab/indooro_sim/storegen/validate.py` (mirror fixes, lines 72-130 only), `tools/sim-lab/docs/STOREGEN.md` (section "Backend rules": divergence register, how to add a case), `.github/workflows/sim-lab.yaml` and `.github/workflows/ci.yaml` (one path line each; both files are shared with other lane `ci` changes, rebase on whichever merges first).
- Product code (`LayoutDocumentValidator.java`) is NOT changed. No API, contract, migration, dependency.
- Depends on: EP-58 `add-synthetic-store-generator` (merged-open-human-tasks, hard). Soft: EP-83 (`wire-generated-store-families-into-benchmark-corpus`, edits generator fixtures), EP-68 (`LayoutDocumentValidatorPropertyTest`, merged; the property tests stay, parity cases are fixed examples shared with Python).
- Lane `simlab`; the two workflow lines are lane `ci` one-liners (checked: no `ci` change touches those lines when this is implemented, else rebase).
- Cloud class 1 (Java runner is pure JUnit: `mvn -B test -Dtest=LayoutDocumentParityTest`).
- Not in the change: the geometry, overlap and reachability checks of the generator (they have their own shared vectors, `test_drift.py::test_ep12_copy_agrees_with_shared_vectors`), generating Python from Java or Java from a rule file (see design), the iOS or admin-ui copies of the rules (`admin-ui/src/editor/validation.ts`, Swift decoding: EP-104), draft-save semantics (`validate` alone), tightening or changing any backend rule.
