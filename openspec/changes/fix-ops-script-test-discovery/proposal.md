## Why

PR #364 (EP-71) reported two things it did not fix. Both were reproduced on 2026-12-06 from the repo root of `eng/integration` (db62ad44).

- `python3 -m unittest discover -s scripts/ops/tests` ends with `Ran 29 tests ... FAILED (errors=6)` (command run 2026-12-06). The six errors are `ModuleNotFoundError` for `backup_postgres`, `export_products`, `load_store_catalog`, `migrate_products_to_store`, `pilot_smoke`, `restore_postgres`. Cause: each `scripts/ops/tests/test_*.py` does `import <script> as x`, the script lives one directory up (`scripts/ops/`), and nothing puts that directory on `sys.path`. Only 23 tests load in this form.
- The CI form `python3 -I -m unittest discover scripts/ops` (`.github/workflows/ci.yaml` line 283, `.github/test-inventory.json` suite `ops-scripts`, `scripts/ops/README.md` line 59) prints `Ran 203 tests ... OK` (same date). It works only because the top-level directory `scripts/ops` is then the import root.
- `docker-compose.yml` line 1 is `version: "3.9"`. `docker compose -f docker-compose.yml config --no-interpolate -q` (Docker Compose v5.7.1, 2026-12-06) prints: ``the attribute `version` is obsolete, it will be ignored``. `docker-compose.dev.yml` and `scripts/ops/restore-compose.yml` have no `version` key.

A developer who follows the natural command sees six errors and 180 tests silently missing. That hides real regressions, so it is a test gate defect, not cosmetics.

## What Changes

- Each of the six test modules inserts `scripts/ops/` into `sys.path` (idempotent, two lines, before the script import), so both discovery forms load all 203 tests.
- CI gets one added step in the existing job (the current step stays unchanged) that runs the `-s scripts/ops/tests` form, so the second form cannot break again unnoticed.
- `docker-compose.yml`: remove line 1 `version: "3.9"`.
- `scripts/ops/tests/test_safety.py` gets one test: no committed compose file at the repo root or in `scripts/ops/` has a top-level `version` key.

## Capabilities

New capability `ops-script-tests` (ADDED only). Related but not modified: `ci-test-gates` (EP-28, still an open change, owns the inventory; this change touches it by one literal command string), `local-dev-stack` (EP-71, unchanged).

## Impact

- Files: `scripts/ops/tests/test_{backup_postgres,export_products,load_store_catalog,migrate_products_to_store,pilot_smoke,restore_postgres}.py` (2-3 lines each), `scripts/ops/tests/test_safety.py` (about 15 lines), `docker-compose.yml` (1 line), `.github/workflows/ci.yaml` (one step), `.github/test-inventory.json` (second command string for suite `ops-scripts`, only if the checker needs it, see design D3), `scripts/ops/README.md` (one line). Estimate about 60 changed lines (guess).
- Dependencies: none hard. Soft EP-28 (inventory checker, `ci.yaml` is shared with EP-61 and EP-67: one writing session at a time in lane `ci`) and EP-71 (compose file context).
- Lane `ci`. The compose one-liner and the `scripts/ops` tests are outside the lane text but small and conflict-free; no other open change lists them (checked 2026-12-06 with `grep` in `docs/engineering/backlog.yaml`).
- Cloud class 1 (all verifiable on Linux; Docker is not required, the compose check is a text check).
- Not in the change: restructuring `scripts/ops` into a package, changing any script behaviour, the slow tests (suite takes about 12 s), `docker-compose.dev.yml`, `k8s/**`, a Docker run of the stack, other suites with the same weakness (not checked, see design open question 2).
