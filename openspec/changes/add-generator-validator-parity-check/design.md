## Context

Facts (verified 2026-12-06 on `origin/eng/integration` 62e6fd4b):

- Java `LayoutDocumentValidator` has four public entry points. A published layout runs all of `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors` (`LayoutService.java:203-205`, `StoreLayoutAdminService.java:117-119` and `198-200`). A draft save runs only `validate`. Errors are `WebApplicationException` 400 with a German message; the message is the only rule identity (42 `throw badRequest(...)` lines, all on one line each ending in `");`).
- Python `validate_backend_rules(layout) -> List[Finding]` (validate.py:72-130) merges the first three into one pass, returns `Finding("E_BACKEND_RULE", msg)` with an English message ending in the Java method name in parentheses. It is called from `validate.check` (validate.py:332-338) with `backend_rules=True` and from the redraw loop of the generator. Geometry (`E_OUTSIDE_GRID`, `E_RANGE`) is a separate function family (`_rects`, `_geometry`); in Java the same rules are inside `validate`.
- Existing drift guards: `tests/storegen/test_drift.py` (EP-12 vectors, five constants by regex). Shared-vector precedent: `spatial/vectors/*.json` read by Java (`SpatialModelVectorTest.vectorDir()` default `../../spatial/vectors`, i.e. repo-relative from the Maven module directory) and Python (`REPO / ...`).
- CI today: `sim-lab.yaml` (job `pytest`, runs `pytest tools/sim-lab/tests`) triggers on `tools/sim-lab/**`, `spatial/vectors/**`, `channel/**`, `recording/schema/**`; applies to every PR base (no `branches` filter on `pull_request`). `ci.yaml` job `backend-test` (`mvn -B verify`, non-draft PRs) runs when the paths-filter `backend` matches (`backend/indooro_server/**`, `spatial/**`, `api/**`, ...); not `tools/sim-lab/**`.
- Differences found by running the Python copy against the Java source (five by the planner, six more by the independent review): see `proposal.md`.

## Goals / Non-Goals

Goals: a shared, human-reviewable case set both validators must agree on; a structural check that a new Java rejection cannot appear unnoticed; every intentional difference written down, with a reason and a way to close it; both sides run in CI whichever side is edited; failure messages that say what to do.

Non-goals: one implementation for both languages; changing backend behaviour; checking generator geometry; checking the admin-ui or Swift copies; proving equivalence (this is example-based, not exhaustive: Java keeps its jqwik properties, EP-68).

## Decisions

### D1 Shared data file, two runners (not code generation, not a service)

`tools/sim-lab/storegen/parity/layout-document-parity.json`, schema id `indooro-layout-parity/1`, structurally checked by the Python test itself with plain asserts (required keys, unique ids, references resolve; no separate schema file, no new dependency).

Alternatives: (a) generate `validate.py` from Java or from a rule file: too large, the Java rules are imperative; (b) call Java from pytest (needs a JVM and Maven in the sim-lab job): heavy, couples jobs; (c) a Java test only that parses `validate.py`: fragile, says nothing about behaviour. Shared cases follow the repo precedent (`spatial/vectors`) and cost one JSON file.

Location: under `tools/sim-lab/storegen/` (lane `simlab`; `sim-lab.yaml` already triggers on it). Java reads it with `System.getProperty("layout.parity.dir", "../../tools/sim-lab/storegen/parity")` like `SpatialModelVectorTest`. `tools/sim-lab/storegen/fixtures/*.layout.json` are read from the sibling path.

### D2 Profile and verdicts

Compared profile is "published": Java `validate` then `validateMobileElementIds` then `validatePublishedShelfRouting` then `validateAnchors` versus Python `validate_backend_rules`. A verdict is `accept` or `reject`. Draft-only behaviour (a layout that `validate` accepts but publish rejects) is covered because the Java runner runs the whole sequence and records which step rejected (`javaStep`), not by a second profile.

Case shape (`cases[]`): `id` (`^[a-z0-9-]+$`, unique), `description`, `layout` (JSON object, or any JSON value for "not an object" cases) or `expand` (`{"base": <layout>, "elementTemplate": {...}, "count": 5001, "idFrom": 1}`, both runners implement the same 12-line expansion so the 5001-element case needs no 1 MB file), `expect: {"java": "accept"|"reject", "python": "accept"|"reject"}`, `message` (id of an entry of `javaMessages`, required when `java` is `reject`; `javaStep` is not stored, the Java runner only prints it in failure texts), optional `divergence` (register id, required exactly when `java != python`).

Number fidelity: cases are written so that Jackson and Python `json` read them identically (no duplicate keys, no `NaN`, integers as integers, `1.0` only where the case is about floats; Jackson reads `1.0` as `DoubleNode`, not integral, as Python reads a float; both reject for ids and `meter`).

### D3 Exact message inventory (structural detector)

`javaMessages[]`: `{id, javaMethod, text, mirror: "mirrored"|"divergent"|"constant", divergence?}`. `text` is the EXACT final string literal of a `throw badRequest(...)` call (e.g. `ist doppelt vorhanden.`), not a fragment: tails such as ` ist erforderlich.` and `ist doppelt vorhanden` overlap, so substring matching is unsafe. The 42 sites carry 38 distinct literals (to be re-counted in task 0.2); equal literals at several sites are one entry (`elements muss eine Liste sein.` four times).

1. Python extractor: for every line of `LayoutDocumentValidator.java` containing `throw`, require the form `throw badRequest(<args>);` on one line and take the LAST argument, which must be a string literal (`re.findall(r'"((?:[^"\\]|\\.)*)"', args)` and the args must end with that literal followed by `)`). If the line is `throw` of anything else, the call spans several lines, or the last argument is not a literal, fail with `cannot parse rejection at line <n>: <line>; update the extractor or the inventory` (never an `IndexError`).
2. The set of extracted literals MUST EQUAL the set of `text` values of `javaMessages` (set equality in both directions: new, removed or reworded rejection fails, naming the literal and line). There is no site count.
3. Java runner: for every case with `java: reject` the exception message ends with the `text` of the case's `message` entry (the full message is `path + literal`; exact tail equality, not contains). A rejecting case therefore proves the literal is the message of that rule.
4. Every non-`constant` entry has at least one case citing it. `constant` is for the 1 MiB document-size limit (pinned by `test_drift.py` constants, not by a 1 MB fixture); the element-count limit has the `expand` case.

Limit stated plainly: an unchanged message with a changed condition (for example the regex of `category`) is caught only by the cases, so cases are chosen at the boundaries (first and last accepted/rejected value of each limit and regex), not one per message.

### D4 Divergences are data, never skips

`divergences[]`: `{id, messages[], java, python, reason, generatorImpact, closeBy}`. A case with different expectations must cite one; the runners fail on (a) different expectations without a divergence id, (b) a divergence id on a case where the actual verdicts agree (`stale divergence D-nn: the copy now agrees; remove it`), (c) a divergence not cited by any case, (d) an actual verdict that differs from `expect`. There is no `skip`, no `xfail`, no environment switch. Case counts are asserted: both runners print `layout parity: N cases, M divergent (ids)` and fail if N is below the number stored in the file (`minCases`), so deleting cases needs a visible diff.

Initial register (written by the implementer after the first run, expected content):

- D-01 beacon rules: `validateBeacon` (duplicate `beaconId`, `identityKey` forms, uuid/major/minor consistency, text and int types). Python accepts. Generator impact none (no beacon elements). Close by: mirror when a generator archetype places beacons (EP-60/EP-83 follow-up) or by deciding the generator never emits them and forbidding the type in `validate_backend_rules`.
- D-02 anchors: `validateAnchors` (`anchorId` pattern and uniqueness). Python accepts. Impact none (`ALLOWED_TYPES`). Close: same.
- D-03 geometry inside `validate` (`x`, `y` finite and inside the grid, `width`/`height` required for non-beacons and bounded, `rotation` number): Python's `validate_backend_rules` does not check; `check()` covers a stricter integer variant through `E_RANGE`/`E_OUTSIDE_GRID`. The comparison runs `validate_backend_rules` only, so the case verdicts differ. Impact none (stricter elsewhere). Close: add a `validate_geometry_like_backend` function, or switch the Python side of the comparison to `check(backend_rules=True, geometry=False)` (open question 2).
- D-04 text limits of `beaconId`/`type` over 200 characters: `type` is mirrored by this change (task 3); `beaconId` rides with D-01.

Mirror fixes in this change (each has a rejecting case that fails before the fix): `\d` becomes `[0-9]` in `CATEGORY_RE` and in the layout-code regex; `strip()` of `category` and of `layoutCode` becomes `_java_trim` (removes characters up to U+0020 only); a shelf with empty category and a non-empty `layoutCode` (also a numeric one: Java `asText("")` of a number is non-empty) or non-empty `productPositions` is rejected; a non-string `layoutCode` that Java would turn into non-empty text is rejected; `meter` must be an int in `0..2147483647`; `type` must be a non-blank string; text length is counted in UTF-16 code units by a helper `_utf16_len` (`len(s.encode("utf-16-le")) // 2`) for `label`, `category` and `type` (Java `String.length`; 101 emoji are 202 units and rejected at the 200 limit); `validate_backend_rules` never raises: a top-level non-object (`[1]`, `"x"`, `null`) returns a rule finding (Java: "Layout muss ein JSON-Objekt sein."). These are corrections of the copy toward the backend, the backend is the reference. Generator output stays byte-identical: `tests/storegen/test_fixtures.py` and `test_build.py` stay green unchanged.

### D5 Generator fixtures as extra cases

`LayoutDocumentParityTest` also runs the five committed `storegen/fixtures/*.layout.json` through the publish sequence and expects accept. This is the end-to-end proof "what the generator emits, the backend publishes" and costs one loop. A fixture change (EP-83 regenerates some) therefore needs the backend job: add `tools/sim-lab/storegen/parity/**` and `tools/sim-lab/storegen/fixtures/**` to the `backend` paths-filter of `ci.yaml` (narrow on purpose: archetypes, schemas and the rest of `storegen/` do not affect the validator, and a wider filter would start the 20-minute backend job with OpenSearch and PostgreSQL for generator-only edits).

### D6 CI wiring

- `sim-lab.yaml` `paths` (both `push` and `pull_request` lists): add `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` and `backend/indooro_server/src/test/java/at/htl/service/LayoutDocumentParityTest.java`. A validator edit then runs `pytest tools/sim-lab/tests` including the inventory check. No new job, no extra minutes on unrelated PRs.
- `ci.yaml` `filters.backend`: add `tools/sim-lab/storegen/parity/**` and `tools/sim-lab/storegen/fixtures/**`. The Java test runs inside the existing `backend-test` job (`mvn -B verify`, non-draft PRs).
- Both are shared workflow files in lane `ci` (serialized; EP-115 is `in-progress` in that lane when this is planned). The implementer claims lane `ci` for the duration of group 4 (note in `backlog.yaml`), keeps the edit to these three lines, and rebases on conflict (ci.yaml is also touched by EP-61, EP-67).
- Testable: `tools/sim-lab/tests/storegen/test_parity_ci_paths.py` parses both workflow files (stdlib only, line-based on the `paths:` and `filters:` blocks, no PyYAML dependency unless sim-lab already pins it: check `constraints.txt`) and asserts the new entries. It runs in the same `sim-lab.yaml` job. A draft PR does not run `backend-test` (`if: ... draft == false`), so the Java evidence in a draft is the local `mvn -B test -Dtest=LayoutDocumentParityTest` output pasted into the PR.

### D7 Reporting

Python: `pytest.param(case, id=case["id"])`; failure text `parity mismatch: case <id> (rule <rule>): fixture expects python=<x>, copy gave <y> [<findings>]. Fix tools/sim-lab/indooro_sim/storegen/validate.py or register a divergence in layout-document-parity.json.` Java: `assertEquals` replaced by a helper that throws `AssertionFailedError` with the same wording plus the rejecting step and message. Both print the one-line summary of D4. No report file, no artifact.

## Data shapes

```json
{ "schema": "indooro-layout-parity/1", "minCases": 60,
  "javaMessages": [ {"id": "id-duplicate", "javaMethod": "validate", "text": ".id ist doppelt vorhanden.", "mirror": "mirrored"} ],
  "divergences": [ {"id": "D-01", "messages": ["beacon-..."], "java": "reject", "python": "accept",
                    "reason": "...", "generatorImpact": "none", "closeBy": "..."} ],
  "cases": [ {"id": "category-nbsp-prefix", "description": "...", "layout": {...},
              "expect": {"java": "reject", "python": "reject"}, "message": "shelf-category-pattern"} ] }
```

## Error cases

- Java file renamed or moved: the Python test fails with the path (not skipped).
- `badRequest` call split over lines, a non-literal last argument, or a `throw` of another kind: the extractor fails with the line number (D3.1), a deliberate review point.
- Case layout unparsable by one runner: fails that runner with the case id.
- Floats: `1e2` style numbers are avoided in cases (Jackson `DoubleNode` vs Python float agree on non-integrality; kept to the few cases named in D2).

## Risks

- Example-based only: a changed regex that no boundary case probes is not seen. Mitigation: boundary rule in D3; the existing jqwik tests stay.
- The structural check couples to the literal text of German messages: rewording a message without changing meaning needs a fixture edit. Accepted: it is a small, visible diff and the same text the Java tests assert.
- Fixing the mirror changes which candidates the generator redraws: if a seed produced a candidate the stricter copy rejects, the redraw loop would pick another draw and the committed fixtures would change. Checked by `test_fixtures.py`; expected no change (generator never emits unusual categories). If it does change, stop and report instead of regenerating fixtures silently.
- Workflow path edits can conflict with EP-61/EP-67 (one line each).

## Migration

None. Data file, tests and a mirror fix. No flag, no schema bump of generator output.

## Open questions for the team

1. Is "backend is the reference, the copy follows" right for all found differences, or should the backend tighten (for example reject Unicode whitespace in `category`)? This change assumes the backend stays as is.
2. D-03: compare `validate_backend_rules` only (register geometry as divergence) or compare `check(..., backend_rules=True)` without the stricter integer rules? Planned default: register, because `check` mixes in rules Java does not have.
3. Fixture location `tools/sim-lab/storegen/parity/` (simlab lane, needs one `ci.yaml` filter line) versus `spatial/vectors/` (already triggers backend CI, but `run_vectors.py` globs that directory and `swift-linux.yaml` would run on every edit). Planned default: the former.
4. Should the beacon and anchor rules be mirrored now (about 60 lines) so D-01 and D-02 do not exist? Planned default: no, the generator never emits those types.
