## Why

`LayoutDocumentValidator.validateBeacon` (`backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java:235-239`) rejects a second beacon only when its `beaconId` string is byte-identical to an earlier one (`ids.add(beaconId)`), or when the normalised uuid/major/minor identity repeats (`:296-300`). The publish-time check `StoreLayoutAdminService.validateAssignedBeacons` (`backend/indooro_server/src/main/java/at/htl/admin/service/StoreLayoutAdminService.java:333-348`) identifies a layout beacon differently: it trims `beaconId`, falls back to trimmed `beaconCode`, then to trimmed `identityKey`, and looks that string up in the store's registry (`id`, `beaconCode`, `identityKey`). So one registered beacon can be placed twice and both elements pass both checks.

Reproduced 2026-12-07 with a scratch main compiled against the sources of `LayoutDocumentValidator` and `BeaconIdentityUtil` and the jars in `~/.m2` (jackson 2.15.3, jakarta.ws.rs-api 3.1.0; no Docker, no database), document `{gridSize 20x20, elements: [two beacons]}`:

| elements | result of `validate` |
|---|---|
| `{beaconId:"B1"}` and `{beaconId:"B1 "}` | ACCEPTED (defect) |
| `{beaconId:"B1"}` and `{beaconCode:"B1"}` | ACCEPTED (defect) |
| `{beaconId:"B1"}` twice | rejected (`beaconId ist doppelt vorhanden.`) |
| `identityKey U:1:1` and `uuid U, major 1, minor 1` | rejected (identity check) |

Both accepted documents also pass `validateAssignedBeacons` when `B1` is an assigned beacon (both elements resolve to the same registry beacon), so one physical beacon can be placed twice in an ACTIVE layout, although the validator's own rule says `beaconId ist doppelt vorhanden` and the editor requirement "Admin editor can place beacons in store context" says the inspector "prevents duplicate placement of the same active beacon". The TypeScript editor already compares `beaconId || beaconCode || identityKey` (`admin-ui/src/editor/validation.ts:141-144`), so the backend, the last gate before publish, is the one that lags.

Source: queue row EP-180 (bug hunt 2026-12-07).

## What Changes

- `LayoutDocumentValidator.validate` computes for every beacon element the same effective beacon key as `validateAssignedBeacons` (trimmed `beaconId`, else trimmed `beaconCode`, else trimmed `identityKey`; case-sensitive; an empty key is no key) and rejects a second element with an equal key with the existing message `.beaconId ist doppelt vorhanden.` (no new literal, so the message inventory of EP-94 stays unchanged). The check runs after the existing identity checks of the element, so every document that is rejected today keeps its message.
- The shared parity fixture `tools/sim-lab/storegen/parity/layout-document-parity.json` (EP-94) gets five cases for it, all citing the existing message id `beacon-id-duplicate` and the existing divergence `D-01`; `minCases` is raised by five.
- `LayoutDocumentValidatorTest` gets direct tests, `tools/sim-lab/docs/STOREGEN.md` one clause in the D-01 row, and a small test pins that the committed generator layouts contain no beacon element.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-layout-management`: one ADDED requirement. No existing requirement of `openspec/specs/store-layout-management/spec.md` or `spatial-store-model` states the validator's beacon uniqueness rule (grep "duplicate"/"doppelt" and "beaconId": only the editor-side lines 243 and 246 and the readiness requirement at 301, which concerns registry identities), so there is nothing to MODIFY. The unarchived EP-94 change adds the parity requirements; this change does not modify them.

## Impact

- Files (Java): `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` (about 20 lines), `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentValidatorTest.java` (tests).
- Files (shared parity data, lane `simlab`): `tools/sim-lab/storegen/parity/layout-document-parity.json` (five cases, `minCases`), `tools/sim-lab/tests/storegen/test_layout_parity.py` (one test), `tools/sim-lab/docs/STOREGEN.md` (D-01 row wording). `tools/sim-lab/indooro_sim/storegen/validate.py` is NOT changed (see design D3).
- Lane `layout`; the layout writer slot is held only nominally by EP-66 (waits for human baselines). The simlab files touched are data and tests; a simlab writer claim for those three paths is noted in `backlog.yaml`.
- Depends on EP-94 (merged: parity fixture, `LayoutDocumentParityTest`, `test_layout_parity.py`). Soft: EP-20 (layout save), EP-14 (unify-beacon-registry-identity, which touches the registry key).
- API: none; no contract change (400 `BAD_REQUEST` for a document that was accepted before). No migration, no new dependency. Cloud class 1 (Linux, Maven and pytest). About 120 to 200 changed lines.
- Behaviour change to state plainly: a layout draft that contains such a pair and is saved today is rejected after this change at save time; stored versions are not re-validated and not migrated (open question 2).
- Not in this change: `validateAssignedBeacons` itself, the TypeScript editor (already compares the three fields; its missing trim is noted in design D4), Swift (no validator), the Python copy `validate.py`, a duplicate check by registry lookup (the validator has no database), other aliasing (`beaconUUID` vs `uuid` is already handled by the identity check).
