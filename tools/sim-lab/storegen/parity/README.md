# Layout document parity (EP-94)

`layout-document-parity.json` (schema `indooro-layout-parity/1`) is the shared case set of the backend
`LayoutDocumentValidator` and the generator copy `validate_backend_rules`. All verdicts of the simulator side are
`simulated` code verdicts, not measurements.

## Format

- `minCases`: both runners fail if fewer cases remain; lowering it is a visible diff of this file.
- `javaMessages[]`: `id`, `javaMethod`, `text` (exact final string literal of one `throw badRequest(...)`),
  `mirror` (`mirrored`, `divergent` with `divergence`, or `constant` for the 1 MiB limit, pinned by `test_drift.py`).
- `divergences[]`: `id`, `messages`, `java`, `python`, `reason`, `generatorImpact`, `closeBy`.
- `cases[]`: `id` (`^[a-z0-9-]+$`), `description`, `layout` (any JSON value) or `expand`
  (`base`, `elementTemplate`, `count`, `idFrom`: base plus `count` template copies with consecutive ids),
  `expect.java` / `expect.python` (`accept` or `reject`), `message` (required when java rejects: the exception
  message must end with that entry's `text`), `divergence` (required exactly when the two verdicts differ).

The compared profile is "published": Java `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`,
`validateAnchors` in that order, versus Python `validate_backend_rules`.

## Commands

    cd backend/indooro_server && ./mvnw -B test -Dtest=LayoutDocumentParityTest
    cd tools/sim-lab && python3 -m pytest tests/storegen/test_layout_parity.py tests/storegen/test_parity_ci_paths.py

Each prints `layout parity: N cases, M divergent (ids)`. A mismatch names the case id, the rule, both verdicts and
the two ways out: fix the copy, or register a divergence. Java also publishes the five committed
`../fixtures/*.layout.json` and expects accept.

## No skips

No skip, xfail or environment switch exists. A divergence is data with a reason; a stale one fails.

## What this does not prove

The check is example-based: a changed regex or limit that no boundary case probes is not seen (cases sit at the
boundaries of each limit and regex). Geometry, overlap and reachability of the generator, and the admin-ui and Swift
copies of the rules, are out of scope.
