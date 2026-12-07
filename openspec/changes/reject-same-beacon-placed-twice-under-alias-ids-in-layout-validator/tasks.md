## 0. Preconditions

- [ ] 0.1 EP-94 is merged on the base branch: `ls tools/sim-lab/storegen/parity/layout-document-parity.json backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java tools/sim-lab/tests/storegen/test_layout_parity.py`.
- [ ] 0.2 Read the real case count and the `D-01` entry: `python3 -c "import json;d=json.load(open('tools/sim-lab/storegen/parity/layout-document-parity.json'));print(len(d['cases']),d['minCases'],[x['id'] for x in d['divergences']])"` (108, 108, D-01..D-04 when planned). The new `minCases` is the count after adding the cases, not a literal 113.
- [ ] 0.3 Reproduce first (scratch, outside the repo): compile `LayoutDocumentValidator.java` and `backend/indooro_server/src/main/java/at/htl/admin/util/BeaconIdentityUtil.java` with `javac` against the jackson-databind/core/annotations, jakarta.ws.rs-api, jakarta.enterprise.cdi-api and jakarta.inject-api jars of `~/.m2`, run `validate` on the four documents of the proposal table; the first two are accepted before the change.
- [ ] 0.4 Claim: lane `layout` (note in `backlog.yaml`) and the three simlab paths named in the proposal; no other simlab file, `validate.py` untouched.

## 1. Tests first (red)

- [ ] 1.1 `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentValidatorTest.java`: new test `rejectsOneBeaconPlacedTwiceUnderAliasIds` using the existing `layout()` helper and a new private helper `beaconElement(String beaconId, String beaconCode, String identityKey)` (null means absent). Cases: (`"B1"`) + (`"B1 "`) rejected; (`"B1"`) + (code `"B1"`) rejected; code `"B1"` twice rejected; (`"  "`, code `"B1"`) + (code `"B1"`) rejected; (id = `<32 hex>:1:1`) + (identityKey `<32 hex>:1:1`) rejected. Assert for each: 400 and `getMessage()` ends with `.beaconId ist doppelt vorhanden.` and starts with `elements[1]`. Red before 2.1 (all five are accepted today).
- [ ] 1.2 Same file, test `acceptsBeaconsWithDifferentEffectiveKeys`: (`"B1"`) + (`"b1"`); (`"B1"`, code `"X"`) + (code `"X"`); (`"B1"`) + (`"B2"`); two beacons without any key (`{}` each, uuid-less). All accepted.
- [ ] 1.3 Same file, test `keepsEarlierMessagesForExistingBeaconDuplicates`: two equal `identityKey`s with different `beaconId` give `.identityKey ist doppelt vorhanden.`; equal `beaconId` with different identity keys give `.beaconId ist doppelt vorhanden.`; same uuid, major, minor under different ids give `.identityKey ist doppelt vorhanden.`. Passes before and after; it is the guard for D2.
- [ ] 1.4 Same file, test `effectiveKeyAgreesWithAssignedBeaconCheck`: a table of eight `(beaconId, beaconCode, identityKey)` triples; the expected key is written out in the table (`"B1 "`, null, null -> `B1`; `"  "`, `" C "`, null -> `C`; null, null, `K` -> `K`; all blank -> empty), and the test calls a package-private static `LayoutDocumentValidator.effectiveBeaconKey(JsonNode)`. The comment names `StoreLayoutAdminService.validateAssignedBeacons` as the twin; no code is shared.
- [ ] 1.5 `tools/sim-lab/storegen/parity/layout-document-parity.json`: add five cases after `beacon-identitykey-duplicate`, each on the grid 20x20 with two beacons at (0,0) and (5,0), ids 1 and 2, no width/height:
  - `beacon-id-trailing-space-duplicate` (`beaconId` `"B1"` and `"B1 "`), `beacon-code-alias-duplicate` (`beaconId` `"B1"` and `beaconCode` `"B1"`): `expect` java `reject`, python `accept`, `message` `beacon-id-duplicate`, `divergence` `D-01`;
  - `beacon-id-case-differs` (`"B1"` and `"b1"`), `beacon-code-ignored-when-id-present` (`beaconId` `"B1"` + `beaconCode` `"X"`, and `beaconCode` `"X"`): `expect` java `accept`, python `accept`;
  - `beacon-blank-id-falls-back-to-code` (`beaconId` `"  "` + `beaconCode` `"B1"`, and `beaconCode` `"B1"`): java `reject`, python `accept`, same message and divergence. (Five cases: three reject, two controls.)
  Raise `minCases` to the new count. Do NOT add a `javaMessages` entry or a divergence (message literal and `D-01` exist). Red: `LayoutDocumentParityTest` fails for the three reject cases ("fixture expects java=reject, validator gave accept").
- [ ] 1.6 `tools/sim-lab/tests/storegen/test_layout_parity.py`: test `test_generator_fixtures_contain_no_beacon_element`: for each `STOREGEN/"fixtures"/*.layout.json`, no element has `type == "beacon"` or any of the keys `beaconId`, `beaconCode`, `identityKey`; message names the file. Green already (pins the premise of design D3).
- [ ] 1.7 Run red: `cd backend/indooro_server && mvn -B -q test -Dtest='LayoutDocumentValidator*Test,LayoutDocumentParityTest'`; expect failures only in 1.1, 1.4 (does not compile until 2.1: fine) and the three reject parity cases. `cd tools/sim-lab && python3 -m pytest tests/storegen -q` is green (the Python side accepts and `D-01` is cited).

## 2. Validator

- [ ] 2.1 `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java`: add `Set<String> beaconKeys = new HashSet<>()` next to `beaconIds` in `validate`, pass it to `validateBeacon`, add `static String effectiveBeaconKey(JsonNode element)` (trim of `asText("")` of `beaconId`, else `beaconCode`, else `identityKey`) and, as last statement of `validateBeacon` (after the identity check), `if (!key.isEmpty() && !beaconKeys.add(key)) throw badRequest(path + ".beaconId ist doppelt vorhanden.");`. The literal `.beaconId ist doppelt vorhanden.` already exists on the exact-match line; the extractor of `test_layout_parity.py` needs a single-line `throw badRequest("...")` form (keep it on one line).
- [ ] 2.2 No change to `StoreLayoutAdminService`, `LayoutService`, any DTO or endpoint.

## 3. Docs

- [ ] 3.1 `tools/sim-lab/docs/STOREGEN.md`: in the D-01 row after "text and integer types" add "alias duplicates of one beacon (beaconId trimmed, beaconCode, identityKey)"; ids unchanged (the test of the divergence ids still passes).
- [ ] 3.2 `docs/engineering/CHANGE-BACKLOG.md` already has the section from planning; nothing else.

## 4. Verification

- [ ] 4.1 `cd backend/indooro_server && mvn -B -q test -Dtest='LayoutDocumentValidator*Test,LayoutDocumentParityTest'` green; the parity run prints `layout parity: N cases` with N the new count and the five committed generator layouts still accepted.
- [ ] 4.2 `cd tools/sim-lab && python3 -m pytest tests/storegen -q` green, and its summary line prints the same N and the same divergent ids as the Java run.
- [ ] 4.3 Re-run the scratch reproduction of 0.3 against the changed class: the first two documents are rejected with `.beaconId ist doppelt vorhanden.`, the last two as before.
- [ ] 4.4 `cd backend/indooro_server && mvn -B -q test -Dtest='LayoutService*Test,StoreLayoutAdminService*Test,LayoutDocument*Test'` (classes that call `validate`; names that do not exist are skipped by `-Dtest` only with `-DfailIfNoTests=false`: add it). Full `mvn -B verify` runs in CI (`ci.yaml` job `backend-test`, non-draft PRs).
- [ ] 4.5 `npx -y @fission-ai/openspec@1.3.1 validate reject-same-beacon-placed-twice-under-alias-ids-in-layout-validator --strict` and `--all --strict`.
- [ ] 4.6 (Mensch: optional) probe stored layouts for alias pairs, for example `select id from layout_versions lv, jsonb_array_elements(lv.layout_json->'elements') e where e->>'type'='beacon' group by id, btrim(coalesce(nullif(btrim(e->>'beaconId'),''),nullif(btrim(e->>'beaconCode'),''),e->>'identityKey')) having count(*) > 1;` (column names to be checked against the Flyway schema; read-only).
