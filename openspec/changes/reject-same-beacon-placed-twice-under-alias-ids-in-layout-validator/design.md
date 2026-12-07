## Context

Verified 2026-12-07 on `origin/eng/integration`:

- `validateBeacon(element, ids, identities, path)` runs for every element with `type` `beacon` (`LayoutDocumentValidator.java:164`). First statement: exact `beaconId` string, blank excluded, `ids.add` (`:236-239`). Then text and integer checks, then `identityKey` forms, then `identities.add(normalised uuid[:major:minor])` (`:296-300`).
- `StoreLayoutAdminService.validateAssignedBeacons` (`:333-348`, called when a layout is created active, `:117-121`, and at activation, `:201`) builds `assigned` from `beacon.id`, `beaconCode`, `identityKey` of the active assignments and resolves each beacon element with `asText("").trim()` of `beaconId`, else `beaconCode`, else `identityKey`. It does not look at duplicates.
- `LayoutService` (legacy mode, `/api/layout/current`) also calls `validate`; legacy layouts have no registry, so the rule is purely structural there.
- No existing test covers the aliases: `LayoutDocumentValidatorTest.permitsUnassignedBeaconsButRejectsDuplicateOrConflictingIdentities` (`:246-279`) uses the exact-duplicate `beaconId` and identity cases only. `jqwik` property tests (`LayoutDocumentValidatorPropertyTest`) build beacons with unique ids `beacon-<n>` and unique majors (`:135-136`), so they are unaffected.
- EP-94 (merged): `layout-document-parity.json` has 108 cases, message `beacon-id-duplicate` (`.beaconId ist doppelt vorhanden.`, mirror `divergent`, divergence `D-01`) and divergence `D-01` "beacon rules not mirrored in Python". `validate_backend_rules` has no beacon logic; `validate.check` rejects every element type outside `shelf`, `checkout`, `entrance` (`validate.py:23,366`), so the generator cannot emit a beacon.

## Goals / Non-Goals

Goals: one physical beacon cannot be placed twice in a layout that passes `validate`, by any spelling that `validateAssignedBeacons` maps to the same registry string; no existing rejection changes its message; the shared parity contract stays intact and records the new rule.

Non-goals: registry lookup in the validator; case-insensitive comparison (the registry compares case-sensitively, `HashSet.contains`); normalising `beaconId` text on save; re-validation or migration of stored layout versions; changing the TypeScript editor or Swift.

## Decisions

### D1 Effective key equals the publish-time key

`effectiveBeaconKey(element)`: `trim(beaconId)`, if empty `trim(beaconCode)`, if empty `trim(identityKey)`, each read as `asText("")` of the node (a non-text node yields its text form exactly as `validateAssignedBeacons` does; objects and arrays yield `""`). Empty key: no check (an unlinked beacon is allowed today and stays allowed; the publish check rejects it for store layouts). Comparison is case-sensitive and exact after trimming, because the registry lookup is.

Using the same derivation is the point: whatever `validateAssignedBeacons` would resolve to the same registry string is one beacon. A shared helper is not introduced across the two classes (different packages, `at.htl.service` versus `at.htl.admin.service`; moving it would touch the admin service for no gain); instead a test pins both derivations on the same table of inputs (task 1.4).

Alternative rejected: replace the exact `beaconId` check by the new key check. It would change which message wins for a document that has a duplicate `beaconId` and a malformed field later in the same element (the exact check fires before the type checks today). The exact check stays first; the alias check runs last in `validateBeacon`.

### D2 Order and messages

Order inside `validateBeacon` stays: exact `beaconId` duplicate, text and integer checks, `identityKey` forms, identity duplicate, then NEW alias duplicate. Precedence for a document that has BOTH a format error and an alias duplicate: the first failing check in this order wins, and inside the second (duplicating) element every format error of that element wins over the alias message, because the alias check is the last statement; a format error in an element after the duplicate is not reached (elements are checked in order and the first throw ends `validate`, as today). Only the exact `beaconId` duplicate precedes the format checks, as before. Pinned by task 1.3b and the scenario "Format error wins over alias duplicate". Consequences: two elements with the same `identityKey` still fail with `.identityKey ist doppelt vorhanden.`; the alias check can only add rejections for pairs the old code accepted. The message is the existing literal `.beaconId ist doppelt vorhanden.` for all aliases, including the `beaconCode` and `identityKey` fallbacks. That is slightly imprecise for a `beaconCode` pair; a new literal (for example `.beaconCode ist doppelt vorhanden.`) would be more exact but is a new row in the EP-94 inventory and a new Python literal check. Decided: reuse, because the user-visible meaning ("this beacon is already placed") is the same and the elements path (`elements[1]`) in the message locates the offender (open question 1).

The set is a new `Set<String> beaconKeys` next to `beaconIds` in `validate`. `beaconIds` keeps the raw exact check.

### D3 Parity with the Python copy: Python validator stays unchanged, the fixture records the rule

The EP-94 contract compares the two validators on the shared cases and requires every difference of verdict to cite a registered divergence. `D-01` already registers "beacon rules" as not mirrored in `validate_backend_rules`, with reason "the generator never emits a beacon element" and closing step "mirror when an archetype places beacons, or forbid the type". The new rule is another beacon rule of the same family, so the right handling under that contract is:

- add the cases with `expect.java` `reject`, `expect.python` `accept`, `divergence` `D-01`, `message` `beacon-id-duplicate` (the Java runner then proves the rejection ends with the literal; the Python runner proves the copy still accepts, so the divergence is not stale);
- add control cases that BOTH accept (case differs, `beaconCode` ignored when `beaconId` is present) so a future over-tightening on one side is seen;
- not extend `validate.py`: mirroring one beacon rule without the other eleven D-01 messages would split D-01 into a mirrored and an unmirrored half and need a second divergence for the rest, for a type the generator cannot produce (`ALLOWED_TYPES`, `validate.py:23`). If a team decision (open question 3) wants beacons mirrored, that is the closing step of D-01 and a separate change.
- check that the generator never emits aliases: `test_layout_parity.py` gets a test that none of the five committed `storegen/fixtures/*.layout.json` contains an element with type `beacon` or a `beaconId`/`beaconCode`/`identityKey` key. Together with `ALLOWED_TYPES` this shows no generated layout can hit the new rule, and `LayoutDocumentParityTest` already proves the five layouts are accepted by the backend after the change (they must stay accepted; task 1.6).

The new `minCases` is the new case count (108 + 5 = 113); the implementer reads the real count first (task 0.2), another change may have added cases.

### D4 Boundary: TypeScript editor and Swift

- Admin-ui `validateLayoutDocument` (`admin-ui/src/editor/validation.ts:141-144`) already builds `beaconId || beaconCode || identityKey` and reports `beacon-duplicate`. It does not trim and uses `||`, so a blank `beaconId` (`"  "`) is truthy and does not fall back to `beaconCode` (the backend falls back after trimming); so `"B1"` and `"B1 "` are not flagged in the browser, but the editor writes `beaconId` from the assigned-beacon list (values of the registry), never free text with spaces; the backend is the gate for hand-edited or imported JSON. No admin-ui change (lane `editor` is not claimed). If the team wants the browser to flag the trimmed case, that is a one-line follow-up (open question 4); not queued, it has no user-visible path today.
- Swift (`swift/indooro-EinkaeuferFinal`): decodes the layout and has no layout validator; a beacon placed twice is not rejected there and need not be, the server publishes the document. No change.
- Android: out of scope.

### D5 No data migration

Stored `layout_versions.layout_json` that already contain a pair keep working; `validate` runs on save and publish of new versions only. A re-save of such a draft is rejected until the duplicate is removed, which is the intended signal. A SQL probe for existing pairs is listed as an optional (Mensch) task, not a gate.

## Data shapes

Rejected after the change: `{"type":"beacon","beaconId":"B1"}` with `{"type":"beacon","beaconId":"B1 "}`; with `{"type":"beacon","beaconCode":"B1"}`; two `{"beaconCode":"B1"}`; `{"beaconId":"U:1:1"}` with `{"identityKey":"U:1:1"}` where `U:1:1` is a valid key of 32 hex digits, major 1, minor 1.
Accepted: `{"beaconId":"B1"}` with `{"beaconId":"b1"}`; `{"beaconId":"B1","beaconCode":"X"}` with `{"beaconCode":"X"}` (first resolves to `B1`); `{"beaconId":"  ","beaconCode":"B1"}` with `{"beaconId":"B2"}`.
Whitespace-only `beaconId` falls through to `beaconCode`: `{"beaconId":"  ","beaconCode":"B1"}` with `{"beaconCode":"B1"}` is rejected.

## Error cases

400 with message `elements[i].beaconId ist doppelt vorhanden.` (i is the index of the second element), through the existing `badRequest`. A non-text `beaconCode` (number) is read with `asText("")` like the publish check; no new type error is added (it would be a new rejection literal).

## Risks

- A layout that is valid today becomes invalid: only pairs that already pass for the wrong reason; stored versions are untouched.
- Derivation drift between the two classes: pinned by task 1.4's table test.
- The rule fires inside `validate`, which also guards the legacy `/api/layout/current` upload: same semantics, no registry needed.

## Migration

None.

## Open questions for the team

1. Reuse `.beaconId ist doppelt vorhanden.` for `beaconCode` and `identityKey` aliases (decided here) or add a distinct literal per field?
2. Should an existing stored layout with an alias pair be reported by a one-off probe or by the readiness report (new finding)? Not in this change.
3. Should the Python copy mirror the beacon rules at all (closing step of D-01)? Planned: no, the generator never emits beacons.
4. Should the TypeScript editor trim before comparing, to agree with the backend? Planned: no, no editor path produces untrimmed ids.
