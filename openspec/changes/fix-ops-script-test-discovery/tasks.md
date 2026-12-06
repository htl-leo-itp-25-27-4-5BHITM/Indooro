## 0. Preconditions

- [x] 0.1 Record the start state (quote in the PR): `python3 -m unittest discover -s scripts/ops/tests 2>&1 | tail -3` (expect `errors=6`), `python3 -I -m unittest discover scripts/ops 2>&1 | tail -3` (expect `Ran 203 tests`, `OK`).
- [x] 0.2 Confirm no open change edits the same files: `grep -rn 'scripts/ops/tests\|docker-compose.yml' openspec/changes/*/tasks.md` and read hits (EP-28 and EP-71 are expected).

## 1. Tests first

- [x] 1.1 In `scripts/ops/tests/test_safety.py` add `test_compose_files_have_no_version_key`: for every `*.yml`/`*.yaml` file directly in the repo root whose name contains `compose` and in `scripts/ops/` (today `docker-compose.yml`, `docker-compose.dev.yml`, `scripts/ops/restore-compose.yml`; assert the list is not empty), fail on any line matching `^version\s*:`; message names the file. Expect it to fail on `docker-compose.yml` until 3.1.

## 2. Import bootstrap

- [x] 2.1 In `test_backup_postgres.py`, `test_export_products.py`, `test_load_store_catalog.py`, `test_migrate_products_to_store.py`, `test_pilot_smoke.py`, `test_restore_postgres.py` add `import sys`, `from pathlib import Path`, and before the script import: `_OPS = str(Path(__file__).resolve().parent.parent)` and `if _OPS not in sys.path: sys.path.insert(0, _OPS)`.
- [x] 2.2 Verify: `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'` and `python3 -I -m unittest discover scripts/ops` both end `OK` with the same count; also run the form without `-I`.

## 3. Compose and CI

- [x] 3.1 Delete line 1 (`version: "3.9"`) and a following blank line if any in `docker-compose.yml`; check `docker compose -f docker-compose.yml config --no-interpolate -q` prints no warning (skip if Docker is missing; the task 1.1 test covers it).
- [x] 3.2 In `.github/workflows/ci.yaml` after the step `Test ops scripts` add `Test ops scripts (tests directory form)` with `run: python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'`; keep the existing step unchanged.
- [x] 3.3 Run `python3 -I scripts/ci/check_test_inventory.py`; it must report no violation with `.github/test-inventory.json` unchanged (it exists on the branch).
- [x] 3.4 `scripts/ops/README.md` line 59 area: add the second command in one line.

## 4. Final verification

- [x] 4.1 `python3 -I -m unittest discover scripts/ops`, the `-s` form, and `python3 -I -m unittest discover -s scripts/dev -p 'test_*.py'` all OK.
- [x] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate fix-ops-script-test-discovery --strict` and `validate --all --strict` pass.
- [x] 4.3 PR description quotes before/after counts; set `docs/engineering/backlog.yaml` status for EP-95. _Set in the merge bookkeeping commit (PR #437)._
